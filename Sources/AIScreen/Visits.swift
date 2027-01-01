import AppKit

/// Characters visiting windows: travelling through doors, riding along when a window is dragged,
/// and dropping back onto the Dock when it goes away
extension Director {
    /// Walk up to a door, knock, go in, come out of another one
    final class Trip {
        enum Stage { case approach, knock, step, enter, between, leave, goodbye }
        var stage = Stage.approach, time = 0.0
        let to: Int?, from: Door, side: Double
        var exit: Door?
        weak var pet: PetActor?
        var petInside = false, petOut = false, petTime = 0.0
        init(to: Int?, from: Door, side: Double, pet: PetActor?) { self.to = to; self.from = from; self.side = side; self.pet = pet }
    }

    /// On stage and free to act, wherever they are
    var present: [Elf] { actors.filter { $0.trip == nil && $0.elf.action != .fall && !$0.elf.isDown }.map(\.elf) }
    /// Those on the Dock; group activities happen there
    var home: [Elf] { present.filter { $0.perch == nil } }

    // MARK: Ground under each character

    func ledge(_ id: Int?) -> Ledge? { id.flatMap { i in ledges.first { $0.id == i } } }

    /// Screen height of the ground at x (elf units)
    func stand(_ perch: Int?, _ x: Double) -> Double {
        guard let l = ledge(perch) else { return footY(x) }
        return l.y + sunk(ledgeSnow(l.id, x * k))
    }

    /// Enough room above for a character, and not right behind the Dock
    private func isHabitable(_ l: Ledge) -> Bool { l.y + 92 < ceiling && l.y > ground.y + 70 }

    /// Visible stretches long enough to live on
    func rooms(_ l: Ledge) -> [ClosedRange<Double>] {
        isHabitable(l) ? l.spans.filter { $0.upperBound - $0.lowerBound >= 150 } : []
    }

    /// The visible stretch someone at x stands on; nil if another window is in front of them
    private func opening(_ l: Ledge, _ x: Double) -> ClosedRange<Double>? {
        l.spans.first { s in
            // Up to the window's own corner it is fine, next to a window in front there must be room for the body
            let a = s.lowerBound < l.left + 1 ? -16.0 : 12, b = s.upperBound > l.left + l.width - 1 ? -16.0 : 12
            return s.upperBound - s.lowerBound >= 60 && x > s.lowerBound + a && x < s.upperBound - b
        }
    }

    func isCovered(_ perch: Int?, _ x: Double) -> Bool { ledge(perch).map { opening($0, x * k) == nil } ?? false }

    /// The stretch this character may walk on, in elf units; nil if there is nothing to stand on.
    /// Behind another window that is the whole top edge.
    func bounds(_ perch: Int?, near x: Double) -> (Double, Double)? {
        guard let id = perch else { return ((ground.minX + 14) / k, (ground.maxX - 14) / k) }
        guard let l = ledge(id), isHabitable(l) else { return nil }
        let s = opening(l, x * k) ?? l.left...l.left + l.width
        return ((s.lowerBound + 10) / k, (s.upperBound - 10) / k)
    }

    /// New window positions. Whoever lives on a window moves along with it.
    func setLedges(_ new: [Ledge]) {
        for l in ledges {
            guard let n = new.first(where: { $0.id == l.id }) else { continue }
            let dx = (n.left - l.left) / k, dy = (n.y - l.y) / k
            guard dx != 0 || dy != 0 else { continue }
            for a in actors where a.elf.perch == l.id { a.elf.carry(dx, dy) }
            for p in pets where p.perch == l.id { p.pet.carry(dx) }
            for d in doors where d.perch == l.id { d.x += dx }
            for i in emotes.indices where emotes[i].perch == l.id { emotes[i].x += dx }
        }
        // Keep the ground for a blink when a window vanishes: long enough to notice, and to sit out flickers while switching
        let needed = Set(actors.compactMap(\.elf.perch) + pets.compactMap(\.perch)), here = Set(new.map(\.id))
        let missing = ledges.filter { !here.contains($0.id) && needed.contains($0.id) && lost[$0.id, default: 0] < 0.25 }
        lost = Dictionary(uniqueKeysWithValues: missing.map { ($0.id, lost[$0.id, default: 0]) })
        ledges = new + missing.map { Ledge(id: $0.id, y: $0.y, left: $0.left, width: $0.width, spans: $0.spans) }
    }

    /// Before each step: update limits, hide whoever is behind another window, and let go of windows that closed or got yanked away
    func holdOn(_ dt: Double) {
        for id in lost.keys { lost[id]! += dt }
        ledges.removeAll { lost[$0.id, default: 0] >= 0.25 }
        defer {
            for a in actors {
                a.covered = isCovered(a.elf.perch, a.elf.x)
                a.cover = max(0, min(1, a.cover + (a.covered ? dt : -dt) / 0.16))
                if a.covered { a.stay = min(a.stay, 20) } // nobody to see up there, so head home before long
            }
            for p in pets {
                p.covered = isCovered(p.perch, p.pet.x)
                p.cover = max(0, min(1, p.cover + (p.covered ? dt : -dt) / 0.16))
            }
        }
        for a in actors where a.elf.perch != nil {
            let e = a.elf
            if a.trip?.stage == .between { continue } // on neither side right now
            guard let b = bounds(e.perch, near: e.x), let l = ledge(e.perch) else { drop(a); continue }
            e.minX = b.0; e.maxX = b.1
            e.ride = Vec(x: l.vx / k, y: l.vy / k)
            let speed = hypot(l.vx, l.vy)
            a.shaken = speed > 2200 ? a.shaken + dt : max(0, a.shaken - dt)
            if a.shaken > 0.14 { a.shaken = 0; drop(a) }
        }
        for p in pets where p.perch != nil {
            guard let b = bounds(p.perch, near: p.pet.x) else { drop(p); continue }
            p.pet.minX = b.0; p.pet.maxX = b.1
        }
    }

    private func drop(_ a: Actor) {
        let e = a.elf
        if let t = a.trip { endTrip(a, t) } else if e.controlled { cancelActivity(calm: false) }
        let from = a.lastY
        e.perch = nil; e.controlled = false; e.faceTo = nil; e.ride = Vec()
        limit(e)
        // Come down next to the others, not on top of them
        let others: [Double] = home.filter { $0 !== e }.map(\.x)
        let near = min(max(e.x, e.minX + 34), e.maxX - 34)
        func free(_ x: Double) -> Bool { x > e.minX + 30 && x < e.maxX - 30 && others.allSatisfy { abs($0 - x) > 48 } }
        e.aim = near
        for d in stride(from: 0.0, through: 500, by: 12) {
            if free(near + d) { e.aim = near + d; break }
            if free(near - d) { e.aim = near - d; break }
        }
        let h = max(0, (from - footY(min(max(e.x, e.minX), e.maxX))) / k) + e.height
        e.fall(from: h)
        open(Parachute(size: k, spread: 20, color: e.species.hashIndex, scale: scale, grip: { [weak self, weak a] in
            guard let self, let a, a.elf.isGliding else { return nil }
            let e = a.elf, hands = mix(e.hand(0), e.hand(1), 0.5)
            return ((e.x + hands.x) * self.k, a.lastY + (e.height + hands.y) * self.k, e.pose.lean)
        }))
        // The pet doesn't stay behind alone
        for p in pets where p.perch != nil && owner(of: p.pet) === e { drop(p) }
    }

    private func drop(_ p: PetActor) {
        p.perch = nil; p.scale = 1; p.alpha = 1
        limit(p.pet)
        p.pet.fall(from: max(0, (p.lastY - footY(min(max(p.pet.x, p.pet.minX), p.pet.maxX))) / k))
        open(Parachute(size: k * 0.62, spread: 9, color: p.pet.kind == .dog ? 2 : 5, scale: scale, grip: { [weak self, weak p] in
            guard let self, let p, p.pet.falling else { return nil }
            return (p.pet.x * self.k, p.lastY + (p.pet.height + 17) * self.k, sin(self.clock * 2.3) * 0.12)
        }))
    }

    private func open(_ p: Parachute) { layer.insertSublayer(p.layer, at: 0); chutes.append(p) }

    // MARK: Travelling

    /// A free place on a window, or on the Dock for nil
    private func landing(_ to: Int?) -> Double? {
        var spans = [(ground.minX + 60) / k...(ground.maxX - 60) / k]
        if let to {
            guard let l = ledge(to) else { return nil }
            spans = rooms(l).map { ($0.lowerBound + 45) / k...($0.upperBound - 45) / k }
        }
        let taken = actors.filter { $0.elf.perch == to }.map(\.elf.x) + doors.filter { $0.perch == to }.map(\.x)
        let tries = spans.flatMap { s in (0..<12).map { _ in Double.random(in: s) } }
        func room(_ x: Double) -> Double { taken.map { abs($0 - x) }.min() ?? 1000 }
        return tries.first { room($0) > 70 } ?? tries.max { room($0) < room($1) }
    }

    /// How many characters fit on a window
    private func capacity(_ l: Ledge) -> Int { min(3, rooms(l).reduce(0) { $0 + Int(($1.upperBound - $1.lowerBound) / 190) + 1 }) }
    private func population(_ id: Int) -> Int { actors.filter { a in a.trip.map { $0.to == id } ?? (a.elf.perch == id) }.count }
    var visitors: Int { actors.filter { a in a.trip.map { $0.to != nil } ?? (a.elf.perch != nil) }.count }
    /// Empty windows first
    private func openWindow(except: Int? = nil) -> Ledge? {
        ledges.filter { $0.id != except && population($0.id) < capacity($0) }.shuffled().min { population($0.id) < population($1.id) }
    }
    var canVisit: Bool { openWindow() != nil && !home.isEmpty }

    func travel(_ e: Elf, to: Int?) {
        guard let a = actors.first(where: { $0.elf === e }), a.trip == nil, e.perch != to, e.height == 0, !e.isDown else { return }
        // Far enough away that it doesn't come up under their feet, and where nobody else is standing if possible
        let others = actors.filter { $0 !== a && $0.elf.perch == e.perch }.map(\.elf.x) + doors.filter { $0.perch == e.perch }.map(\.x)
        func spot(_ d: Double) -> Double { min(max(e.x + d * 74, e.minX + 42), e.maxX - 42) }
        func room(_ x: Double) -> Double { min(80, others.map { abs($0 - x) }.min() ?? 80) + min(60, abs(x - e.x)) * 2 }
        let x = room(spot(1)) + (e.pose.yaw > 0 ? 8 : 0) >= room(spot(-1)) ? spot(1) : spot(-1)
        let door = Door(at: x, perch: e.perch, style: .random(in: 0..<Door.styles), weather: weather, scale: scale)
        add(door)
        let pet = pets.first { owner(of: $0.pet) === e && $0.perch == e.perch && !$0.pet.controlled && $0.pet.height == 0 && abs($0.pet.x - e.x) < 260 }
        pet?.pet.controlled = true
        e.controlled = true
        e.perform(.idle)
        e.faceTo = door.x
        a.trip = Trip(to: to, from: door, side: e.x < x ? -1 : 1, pet: pet)
    }

    private func add(_ d: Door) {
        d.layers.forEach { layer.addSublayer($0) }; doors.append(d)
        for s in [-1.0, 1] { emote(d.x + s * 40, 5, 2, perch: d.perch) } // crumbs of earth or snow
    }

    func endTrip(_ a: Actor, _ t: Trip) {
        t.from.closing = true; t.exit?.closing = true
        if let p = t.pet { p.pet.controlled = false; p.pet.goal = nil; p.scale = 1; p.alpha = 1; p.inside = false }
        a.scale = 1; a.alpha = 1; a.inside = false; a.trip = nil
        a.elf.controlled = false; a.elf.faceTo = nil
    }

    func updateTrips(_ dt: Double) {
        func ease(_ t: Double) -> Double { let c = max(0, min(1, t)); return c * c * (3 - 2 * c) }
        /// Steps inside are only a little smaller; the doorway hides the rest
        let threshold = 0.84, deep = 0.76
        for a in actors {
            guard let t = a.trip else { continue }
            let e = a.elf, d = t.from
            t.time += dt
            func go(_ s: Trip.Stage) { t.stage = s; t.time = 0 }
            switch t.stage {
            case .approach: // walks up while the door is still coming out of the ground
                let beside = min(max(d.x + t.side * 44, e.minX + 28), e.maxX - 28)
                t.pet?.pet.goal = d.x + t.side * 78
                if e.goal == nil, t.time > 0.35 {
                    if abs(e.x - beside) > 5 { e.faceTo = nil; send(e, beside, .walk) } else {
                        e.faceTo = d.x
                        if d.isUp { e.perform(.knock); go(.knock) }
                    }
                }
                if t.time > 8 { endTrip(a, t) }
            case .knock:
                e.faceTo = d.x
                if t.time > 0.95 { d.unlocked = true }
                if d.isOpen { e.faceTo = nil; send(e, d.x, .walk); go(.step) }
                if t.time > 6 { endTrip(a, t) }
            case .step:
                if e.goal == nil { if abs(e.x - d.x) < 6 { go(.enter) } else { send(e, d.x, .walk) } }
                if t.time > 6 { endTrip(a, t) }
            case .enter:
                a.scale = mix(1, threshold, ease(t.time / 0.4))
                if t.time > 0.4 { a.inside = true; go(.between) }
            case .between: // further in, making room for the pet; then the door falls shut behind them
                if a.alpha > 0 { a.scale = mix(threshold, deep, ease(t.time / 0.5)) }
                if let p = t.pet, !t.petInside {
                    p.pet.goal = d.x
                    if abs(p.pet.x - d.x) < 7 || t.time > 2.2 {
                        t.petTime += dt
                        p.scale = mix(1, threshold, ease(t.petTime / 0.3))
                        if t.petTime > 0.3 { t.petInside = true; p.inside = true; t.petTime = 0 }
                    }
                    break
                }
                guard t.time > 0.35 else { break }
                d.closing = true
                guard d.isShut else { break }
                a.alpha = 0; t.pet?.alpha = 0
                let to = landing(t.to) == nil ? nil : t.to, x = landing(to)! // the window may be gone by now
                let out = Door(at: x, perch: to, style: d.style, unlocked: true, weather: weather, scale: scale)
                add(out); t.exit = out
                e.perch = to; e.ride = Vec()
                if let b = bounds(to, near: x) { e.minX = b.0; e.maxX = b.1 }
                e.place(at: x); e.faceTo = nil; e.perform(.idle)
                if let p = t.pet { p.perch = to; p.pet.goal = nil; p.pet.minX = e.minX; p.pet.maxX = e.maxX; p.pet.place(at: x) }
                go(.leave)
            case .leave:
                guard let d = t.exit else { break }
                if !d.isShut { a.alpha = 1; t.pet?.alpha = 1 } // was standing behind the door
                if !d.isOpen { t.time = 0; a.scale = threshold; t.pet?.scale = deep; break }
                a.scale = mix(threshold, 1, ease(t.time / 0.45)); a.inside = false
                if t.time > 0.45 {
                    a.scale = 1
                    send(e, e.x + (e.x - e.minX > e.maxX - e.x ? -1 : 1) * 62, .walk)
                    go(.goodbye)
                }
            case .goodbye:
                if let p = t.pet, !t.petOut {
                    t.petTime += dt
                    if t.petTime > 0.45 { p.inside = false; p.scale = mix(deep, 1, ease((t.petTime - 0.45) / 0.35)) }
                    if t.petTime > 0.8 { t.petOut = true; p.scale = 1; p.pet.controlled = false }
                    break
                }
                if t.time > 0.7 { t.exit?.closing = true }
                if e.goal == nil || t.time > 5 {
                    endTrip(a, t)
                    a.stay = .random(in: 45...100)
                    if e.perch != nil { e.longForRest() } // have a seat on the edge
                    e.perform(.wave)
                }
            }
        }
        doors.removeAll { d in
            if let p = d.perch, ledge(p) == nil { d.closing = true } else { d.lastY = stand(d.perch, d.x) }
            let n = max(1, Int((dt * 120).rounded(.up)))
            for _ in 0..<n where !d.update(dt / Double(n)) { d.remove(); return true }
            d.move(to: CGPoint(x: d.x * k, y: (d.lastY ?? 0) - 2), hidden: isCovered(d.perch, d.x))
            return false
        }
    }

    /// Windows are a popular place: somebody is always on the way there or back
    func planVisits(_ dt: Double) {
        for a in actors where a.elf.perch != nil && a.trip == nil { a.stay -= dt }
        guard party <= 0 else { return }
        // A window that just turned up makes them curious
        let here = Set(ledges.filter { !rooms($0).isEmpty }.map(\.id))
        if !here.subtracting(known).isEmpty { visitIn = min(visitIn, 1.2) }
        known = here
        visitIn -= dt
        guard visitIn < 0 else { return }
        visitIn = 1.5
        if let a = actors.first(where: { $0.elf.perch != nil && $0.trip == nil && $0.stay < 0 && !$0.elf.controlled && !$0.elf.isDown && $0.elf.height == 0 }) {
            travel(a.elf, to: visiting && Double.random(in: 0...1) < 0.4 ? openWindow(except: a.elf.perch)?.id : nil)
            return
        }
        // About half of them, and never two doors at once on the Dock
        guard visiting, visitors < max(1, min(5, (actors.count + 1) / 2)), !doors.contains(where: { $0.perch == nil }), let l = openWindow() else { return }
        if let e = awakeFirst().first(where: { !$0.controlled && $0.height == 0 }) { travel(e, to: l.id); visitIn = .random(in: 3...8) }
    }

    /// From the menu
    func sendVisitor() {
        guard let l = openWindow(), let e = awakeFirst().first(where: { !$0.controlled && $0.height == 0 }) else { return }
        travel(e, to: l.id)
    }

    func callHome() {
        for e in present where e.perch != nil {
            if e.controlled { cancelActivity(calm: false) }
            travel(e, to: nil)
        }
        visitIn = 40
    }

    // MARK: Conversation

    /// Neighbours having a rest turn to each other and chat, taking turns to talk
    func updateChats(_ dt: Double) {
        chatIn -= dt
        guard chatIn < 0 else { return }
        chatIn = 0.4
        let free = present.filter { !$0.controlled && ($0.action == .sit || $0.action == .idle) }
        for e in actors.map(\.elf) { e.talkTo = nil; e.talking = false }
        for (perch, group) in Dictionary(grouping: free, by: \.perch) {
            _ = perch
            let row = group.sorted { $0.x < $1.x }
            var i = 0
            while i + 1 < row.count {
                let a = row[i], b = row[i + 1], seed = Double(a.species.hashIndex * 7 + b.species.hashIndex * 3)
                if b.x - a.x < 100, sin(clock * 0.16 + seed) > 0.1 {
                    a.talkTo = b.x; b.talkTo = a.x
                    let turn = sin(clock * 1.3 + seed) + 0.5 * sin(clock * 0.71 + seed * 2)
                    if turn > 0.25 { a.talking = true } else if turn < -0.25 { b.talking = true }
                    i += 2
                } else { i += 1 }
            }
        }
    }
}
