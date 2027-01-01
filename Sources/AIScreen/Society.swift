import AppKit

/// How characters react to each other: looking over, giggling, helping somebody up
extension Director {
    struct Rescue { let helper: Elf, faller: Elf; var time = 0.0, arrived = false, done = false }

    func happened(_ what: Elf.Event, to e: Elf) {
        let wet = weather.isWet
        switch what {
        case .puff: emote(e.x + e.face * 20, 44, 2, perch: e.perch)
        case .sweat: emote(e.x + e.side(e.spare) * 22, 58, 3, perch: e.perch)
        case .stars: for d in [-13.0, 4, 17] { emote(e.x + d - (e.action == .trip ? -e.dir * 30 : 0), e.action == .trip ? 30 : 62, 1, perch: e.perch) }
        case .drops: onWater(e.perch, (e.x + e.dir * 38) * k)
        case .love: emote(e.x + e.dir * 12, 66, 0, perch: e.perch)
        case .seeds: for i in 0..<5 { emote(e.x + e.dir * (22 + Double(i) * 6), 42 + .random(in: -6...12), 4, perch: e.perch) }
        case .splash:
            if e.perch == nil, wet || weather == .snow { burst(e.x, 2, e.isDown ? 22 : 14, water: wet) } else if e.isDown { emote(e.x - 10, 4, 2, perch: e.perch); emote(e.x + 12, 6, 2, perch: e.perch) }
            if e.isDown { call(help: e) }
        }
    }

    /// Somebody close by may walk over and offer a hand
    private func call(help e: Elf) {
        guard rescue == nil, Double.random(in: 0...1) < helpChance else { return }
        let near = present.filter { $0 !== e && $0.perch == e.perch && !$0.controlled && $0.height == 0 && $0.action != .nap && abs($0.x - e.x) < 230 }
        guard let h = near.min(by: { abs($0.x - e.x) < abs($1.x - e.x) }) else { return }
        h.controlled = true; h.faceTo = nil
        e.helpComing = true
        // With an umbrella in the right hand, the left one has to be on the near side
        let s: Double = h.isCarrying ? 1 : h.x > e.x ? 1 : -1, to = e.x + s * 36
        send(h, to > h.maxX - 28 || to < h.minX + 28 ? e.x - s * 36 : to, abs(h.x - e.x) > 110 ? .run : .walk)
        rescue = Rescue(helper: h, faller: e)
    }

    func updateSociety(_ dt: Double) {
        for i in cues.indices { cues[i].wait -= dt }
        for c in cues where c.wait <= 0 && !c.who.controlled && present.contains(where: { $0 === c.who }) && c.who.height == 0 { c.who.perform(c.what) }
        cues.removeAll { $0.wait <= 0 }
        if var r = rescue {
            r.time += dt
            let h = r.helper, f = r.faller
            let gone = !actors.contains { $0.elf === h } || !actors.contains { $0.elf === f } || h.action == .fall || f.action == .fall || h.perch != f.perch
            if gone || r.time > 7 || (!r.arrived && !f.isDown) {
                f.helpComing = false
                if h.action != .fall { h.controlled = false; h.faceTo = nil }
                rescue = nil
            } else {
                if !r.arrived, h.goal == nil { r.arrived = true; r.time = 0; h.faceTo = f.x; h.perform(.lend) }
                if r.arrived, r.time > 0.55 { f.helpComing = false }
                if r.arrived, r.time > 1.5, !r.done { r.done = true; emote((h.x + f.x) / 2, 78, 0, perch: h.perch) }
                rescue = r
                if r.arrived, r.time > 2 { h.controlled = false; h.faceTo = nil; h.perform(.wave); rescue = nil }
            }
        }
        // Whatever moves catches the eye, and somebody lying on the floor even more so
        lookIn -= dt
        guard lookIn < 0 else { return }
        lookIn = 0.35
        for a in actors {
            let e = a.elf
            guard !e.controlled, e.action == .idle || e.action == .sit else { e.watch = nil; continue }
            let others = actors.map(\.elf).filter { $0 !== e && $0.perch == e.perch && abs($0.x - e.x) < 190 }
            if let f = others.first(where: { $0.isDown }) { e.watch = (f.x, true); continue }
            let busy = others.filter { [.run, .dance, .jump, .stomp, .sneeze, .wobble, .lend].contains($0.action) || ($0.action == .walk && abs($0.x - e.x) < 90) }
            if e.perch == nil, busy.isEmpty, let h = hatchling, h.isExciting, abs(h.focus / k - e.x) < 200 { e.watch = (h.focus / k, false); continue }
            e.watch = busy.min { abs($0.x - e.x) < abs($1.x - e.x) }.map { ($0.x, false) }
        }
    }

    /// Eggs turn up in the grass every now and then
    func updateSpring(_ dt: Double) {
        if let h = hatchling, !h.update(dt, ground: ground, floor: { [unowned self] in footY($0 / k) }, hurry: weather != .spring) { h.layer.removeFromSuperlayer(); hatchling = nil }
        guard weather == .spring, ground.isDock, hatchling == nil else { return }
        nextEgg -= dt
        if nextEgg < 0 { layEgg() }
    }

    func layEgg() {
        guard hatchling == nil, ground.isDock, ground.maxX - ground.minX > 200 else { return }
        nextEgg = .random(in: 60...150)
        let xs = (0..<14).map { _ in Double.random(in: ground.minX + 60...ground.maxX - 60) }, taken = home.map { $0.x * k }
        func room(_ x: Double) -> Double { taken.map { abs($0 - x) }.min() ?? 999 }
        let h = Hatchling(at: xs.max { room($0) < room($1) }!, scale: scale)
        layer.addSublayer(h.layer); hatchling = h
    }

    /// From the menu: everybody does what the weather calls for
    func reactToWeather() {
        cancelActivity()
        let own = Elf.moves(for: weather).map(\.0)
        for (i, e) in present.filter({ !$0.controlled }).shuffled().enumerated() {
            let wait = Double(i) * 0.35
            if i == 0, weather.isWet || weather == .snow || weather == .fog || weather == .wind {
                cues.append((e, .run, wait)); cues.append((e, weather == .fog || weather == .wind ? .trip : .slip, wait + 1.1))
            } else { cues.append((e, own.randomElement() ?? [.stretch, .yawn, .think].randomElement()!, wait)) }
        }
    }
}
