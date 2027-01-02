import AppKit

/// Characters visiting windows: floating up on balloons, riding along when a window is dragged,
/// and dropping back onto the Dock when it goes away
extension Director {
    /// Blow up some balloons, float over, let go of them
    final class Trip {
        enum Stage { case ready, fly, land }
        var stage = Stage.ready, time = 0.0
        /// Window to go to, nil for the Dock
        var to: Int?
        /// Floats away and doesn't come back for now
        var leaving = false
        weak var pet: PetActor?
        var balloons: Balloons?, petBalloon: Balloons?
        // Flight: screen positions in elf units. `aim` follows a window that is being moved.
        var from = Vec(), aim = Vec(), lasts = 3.0, spot = 0.0, chosen = false, speed = Vec()
        init(to: Int?, pet: PetActor?) { self.to = to; self.pet = pet }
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
        p.perch = nil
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
    func landing(_ to: Int?) -> Double? {
        var spans = [(ground.minX + 60) / k...(ground.maxX - 60) / k]
        if let to {
            guard let l = ledge(to) else { return nil }
            spans = rooms(l).map { ($0.lowerBound + 45) / k...($0.upperBound - 45) / k }
        }
        let taken = actors.compactMap { a -> Double? in
            if let t = a.trip, t.chosen { return t.to == to && !t.leaving ? (ledge(to)?.left ?? 0) / k + t.spot : nil } // on the way there
            return a.elf.perch == to ? a.elf.x : nil
        }
        let tries = spans.flatMap { s in (0..<12).map { _ in Double.random(in: s) } }
        func room(_ x: Double) -> Double { taken.map { abs($0 - x) }.min() ?? 1000 }
        return tries.first { room($0) > 70 } ?? tries.max { room($0) < room($1) }
    }

    /// How many characters fit on a window
    private func capacity(_ l: Ledge) -> Int { min(3, rooms(l).reduce(0) { $0 + Int(($1.upperBound - $1.lowerBound) / 190) + 1 }) }
    private func population(_ id: Int) -> Int { actors.filter { a in a.trip.map { $0.to == id && !$0.leaving } ?? (a.elf.perch == id) }.count }
    var visitors: Int { actors.filter { a in a.trip.map { $0.to != nil && !$0.leaving } ?? (a.elf.perch != nil) }.count }
    /// Empty windows first
    func openWindow(except: Int? = nil) -> Ledge? {
        ledges.filter { $0.id != except && population($0.id) < capacity($0) }.shuffled().min { population($0.id) < population($1.id) }
    }
    var canVisit: Bool { openWindow() != nil && !home.isEmpty }

    func travel(_ e: Elf, to: Int?) {
        guard let a = actors.first(where: { $0.elf === e }), a.trip == nil, e.perch != to, e.height == 0, !e.isDown else { return }
        begin(a, Trip(to: to, pet: companion(of: a)))
        e.perform(.peek) // looks where to go
    }

    /// The pet, if it is close enough to come along
    func companion(of a: Actor) -> PetActor? {
        pets.first { !$0.gone && owner(of: $0.pet) === a.elf && $0.perch == a.elf.perch && !$0.pet.controlled && $0.pet.height == 0 && abs($0.pet.x - a.elf.x) < 260 }
    }

    func begin(_ a: Actor, _ t: Trip) {
        t.pet?.pet.controlled = true
        a.elf.controlled = true; a.elf.faceTo = nil
        a.trip = t
    }

    /// The dragon has wings of its own
    private func inflate(_ a: Actor, _ t: Trip) {
        let e = a.elf
        if e.species != .dragon {
            let b = Balloons(size: k, count: 3, color: e.species.hashIndex, scale: scale) { [weak self, weak a] in
                guard let self, let a else { return nil }
                let h = a.elf.hand(1)
                return ((a.elf.x + h.x) * self.k, a.lastY + (a.elf.height + h.y) * self.k)
            }
            t.balloons = b; balloons.append(b); layer.addSublayer(b.layer)
        }
        if let p = t.pet {
            let b = Balloons(size: k * 0.85, count: 1, color: e.species.hashIndex + 1, scale: scale) { [weak self, weak p] in
                guard let self, let p else { return nil }
                return (p.pet.x * self.k, p.lastY + (p.pet.height + 15) * self.k)
            }
            t.petBalloon = b; balloons.append(b); layer.addSublayer(b.layer)
        }
    }

    /// Where the flight ends at the moment
    private func target(_ t: Trip) -> Vec {
        if let to = t.to, let l = ledge(to), bounds(to, near: l.left / k + t.spot) != nil, !isCovered(to, l.left / k + t.spot) {
            let x = l.left / k + t.spot
            return Vec(x: x, y: stand(to, x) / k)
        }
        if t.to != nil { t.to = nil; t.spot = landing(nil) ?? (ground.minX + ground.maxX) / 2 / k } // the window is gone: back to the Dock
        return Vec(x: t.spot, y: stand(nil, t.spot) / k)
    }

    func takeOff(_ a: Actor, _ t: Trip, from: Vec) {
        let e = a.elf
        if t.balloons == nil { inflate(a, t) }
        t.from = from
        if t.leaving { t.aim = sky(near: e.x) } else {
            let x = landing(t.to) ?? landing(nil) ?? e.x
            if landing(t.to) == nil { t.to = nil }
            t.spot = x - (ledge(t.to)?.left ?? 0) / k; t.chosen = true
            t.aim = target(t)
        }
        t.lasts = max(2.8, min(9, (t.aim - from).length * k / 125 + 1))
        t.stage = .fly; t.time = 0
        e.perch = nil; e.ride = Vec(); e.faceTo = nil
        e.minX = -4000; e.maxX = 9000
        e.perform(.float)
        place(a, from)
        if let p = t.pet { p.perch = nil; p.pet.goal = nil; p.pet.minX = -4000; p.pet.maxX = 9000; float(p, from + Vec(x: p.pet.x - e.x, y: 0), glide: 1) }
    }

    private func place(_ a: Actor, _ at: Vec) { a.elf.carried(to: at.x, height: at.y - stand(nil, at.x) / k); a.lastY = stand(nil, at.x) }
    /// The pet hangs beside its owner
    private func float(_ p: PetActor, _ at: Vec, glide: Double) {
        let x = mix(p.pet.x, at.x, glide), y = mix(p.lastY / k + p.pet.height, at.y, glide)
        p.pet.carried(to: x, height: max(0.01, y - stand(nil, x) / k)); p.lastY = stand(nil, x)
    }

    /// Gentle start, steady in between, gentle arrival
    private func along(_ u: Double) -> Double {
        let a = 0.24, b = 0.34, v = 1 / (1 - a / 2 - b / 2)
        if u < a { return v * u * u / (2 * a) }
        if u > 1 - b { let r = 1 - u; return 1 - v * r * r / (2 * b) }
        return v * (u - a / 2)
    }

    func endTrip(_ a: Actor, _ t: Trip) {
        t.balloons?.release(); t.petBalloon?.release()
        if let p = t.pet { p.pet.controlled = false; p.pet.goal = nil }
        a.trip = nil
        a.elf.controlled = false; a.elf.faceTo = nil
    }

    func updateTrips(_ dt: Double) {
        for a in actors {
            guard let t = a.trip else { continue }
            let e = a.elf
            t.time += dt
            switch t.stage {
            case .ready:
                t.pet?.pet.goal = e.x + (t.pet.map { $0.pet.x < e.x } == true ? -30 : 30)
                let pause = t.leaving ? 1.5 : 0.8
                guard t.time > pause else { break }
                if t.balloons == nil, e.species != .dragon || (t.pet != nil && t.petBalloon == nil) { inflate(a, t) }
                if e.action != .hold { e.perform(.hold) }
                guard t.time > pause + 1.1 else { break }
                // Hidden behind another window: don't appear out of nowhere in front of it, come from above instead
                if a.covered {
                    if t.leaving { endTrip(a, t); remove(a); continue }
                    a.cover = 0
                    takeOff(a, t, from: sky(near: e.x))
                } else { takeOff(a, t, from: Vec(x: e.x, y: stand(e.perch, e.x) / k)) }
            case .fly:
                let u = min(1, t.time / t.lasts), s = along(u)
                if !t.leaving { let g = target(t); t.aim = t.aim + (g - t.aim) * (1 - exp(-5 * dt)); t.aim = mix(t.aim, g, u * u) }
                // Straight up first, and down onto the spot from above
                let top = min(ceiling, ground.y + 1200) / k - 84, rise = min(160, (t.aim - t.from).length * 0.45)
                let c1 = t.from + Vec(x: 0, y: t.from.y > t.aim.y + 250 ? -rise * 0.6 : rise), over = t.leaving ? -rise * 0.5 : max(12, min(70, top - t.aim.y)), c2 = t.aim + Vec(x: 0, y: over)
                let r = 1 - s, sway = sin(t.time * 1.25) * 7 * sin(u * .pi) + e.gust * 10 * sin(u * .pi)
                let at = t.from * (r * r * r) + c1 * (3 * r * r * s) + c2 * (3 * r * s * s) + t.aim * (s * s * s) + Vec(x: sway, y: 0)
                if dt > 0 { e.drift = mix(e.drift, (at.x - e.x) / dt, 1 - exp(-4 * dt)) }
                place(a, at)
                if let p = t.pet { float(p, at + Vec(x: p.pet.x < e.x ? -32 : 32, y: 4 * sin(t.time * 1.7) * sin(u * .pi)), glide: u > 0.97 ? 1 : 1 - exp(-7 * dt)) }
                guard u >= 1 else { break }
                if t.leaving { endTrip(a, t); remove(a); continue }
                e.perch = t.to
                if let b = bounds(t.to, near: at.x) { e.minX = b.0; e.maxX = b.1 }
                e.touchDown()
                if let p = t.pet { p.perch = t.to; p.pet.minX = e.minX; p.pet.maxX = e.maxX; p.pet.carried(to: p.pet.x, height: 0) }
                t.balloons?.release(); t.petBalloon?.release()
                t.stage = .land; t.time = 0
            case .land:
                guard t.time > 0.7 else { break }
                endTrip(a, t)
                a.stay = .random(in: 45...100)
                if e.perch != nil { e.longForRest() } // have a seat on the edge
                e.perform(.wave)
            }
        }
        let wind = weather == .wind ? 0.8 : weather == .storm ? 0.4 : 0.05
        balloons.removeAll { if $0.update(dt, wind: wind) { return false }; $0.layer.removeFromSuperlayer(); return true }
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
        // About half of them, and never more than two in the air
        guard visiting, visitors < max(1, min(6, (actors.count + 1) / 2)), actors.filter({ $0.trip != nil }).count < 2, let l = openWindow() else { return }
        // Now and then a friend goes to the same place
        let friendly = meeting.flatMap { m in ledges.first { $0.id == m && population(m) < capacity($0) } } ?? l
        if let e = awakeFirst().first(where: { !$0.controlled && $0.height == 0 }) {
            travel(e, to: friendly.id)
            meeting = meeting == nil && Double.random(in: 0...1) < 0.35 ? l.id : nil
            visitIn = meeting != nil ? .random(in: 1...2) : .random(in: 4...11)
        }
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
