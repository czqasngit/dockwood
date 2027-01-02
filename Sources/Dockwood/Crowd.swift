import AppKit

/// Who is around: a few of the invited characters at a time. They take turns, floating in and out on balloons,
/// so nobody ever pops up or vanishes.
extension Director {
    static let crowdChoices = [0, 1, 3, 5, 8, 12, everyoneComes]
    static let everyoneComes = 99

    /// Automatic: as many as look comfortable on this Dock
    func crowdSize(_ choice: Int) -> Int { choice > 0 ? choice : max(3, min(9, Int((ground.maxX - ground.minX) / 200))) }

    /// Invited characters and how many of them may be here at once
    func invite(_ list: [Species], choice: Int) {
        guests = list; crowdChoice = choice; managed = true
        if !settled, !list.isEmpty, ground.maxX > ground.minX { // the first ones have been here all along
            settled = true
            var first: [Species] = []
            while first.count < min(crowdSize(choice), list.count), let s = nextGuest(besides: first) { first.append(s) }
            setCast(first); scatter()
            refreshPets()
        }
        crowdIn = min(crowdIn, 0.3)
    }

    /// Small groups with gaps between them rather than an even row, some already sitting
    private func scatter() {
        let gaps = actors.map { _ in pow(Double.random(in: 0...1), 2.5) + 0.02 } + [Double.random(in: 0.05...0.5)], sum = gaps.reduce(0, +)
        for (i, a) in actors.shuffled().enumerated() {
            let free = max(0, a.elf.maxX - a.elf.minX - 80 - Double(actors.count) * 52)
            a.elf.place(at: a.elf.minX + 40 + Double(i) * 52 + free * gaps[0...i].reduce(0, +) / sum)
            if Bool.random() { a.elf.perform(.sit) }
            a.since = clock - .random(in: 0...90)
        }
    }

    /// Whoever has been away the longest; somebody with a pet first if there is no pet around
    private func nextGuest(besides here: [Species]) -> Species? {
        let away = guests.filter { !here.contains($0) }
        let owners = wantedPets.map(\.owner)
        if !here.contains(where: owners.contains), let o = away.filter(owners.contains).randomElement() { return o }
        return away.shuffled().min { lastSeen[$0, default: -1] < lastSeen[$1, default: -1] }
    }

    func updateCrowd(_ dt: Double) {
        guard managed else { return }
        crowdIn -= dt; swapIn -= dt
        guard crowdIn < 0, party <= 0, ground.maxX - ground.minX > 120 else { return }
        crowdIn = 1
        let staying = actors.filter { $0.trip?.leaving != true }, most = min(crowdSize(crowdChoice), guests.count)
        func free(_ a: Actor) -> Bool { a.trip == nil && !a.elf.controlled && a.elf.height == 0 && !a.elf.isDown && a.elf.action != .fall }
        if let a = staying.first(where: { !guests.contains($0.elf.species) && free($0) }) { return leave(a) }
        if staying.count > most {
            if let a = staying.filter(free).min(by: { $0.since < $1.since }) { leave(a) }
        } else if staying.count < most {
            if let s = nextGuest(besides: actors.map(\.elf.species)) { arrive(s); crowdIn = .random(in: 1.5...5) }
        } else if guests.count > most, swapIn < 0, most > 0 {
            swapIn = .random(in: 45...110)
            if let a = staying.filter(free).min(by: { $0.since < $1.since }) { leave(a); crowdIn = most < 3 ? 1 : .random(in: 3...14) } // a little quieter for a while
        }
    }

    func arrive(_ s: Species) {
        let a = makeActor(s), e = a.elf
        actors.append(a); a.since = clock
        refreshPets()
        let window = visiting && Double.random(in: 0...1) < 0.3 ? openWindow()?.id : nil
        let pet = pets.first { !$0.gone && owner(of: $0.pet) === e }
        pet?.pet.controlled = true
        e.controlled = true
        let t = Trip(to: window, pet: pet)
        a.trip = t
        e.place(at: landing(window) ?? (e.minX + e.maxX) / 2)
        e.dressNow()
        takeOff(a, t, from: sky(near: e.x))
    }

    func leave(_ a: Actor) {
        let e = a.elf
        lastSeen[e.species] = clock
        let t = Trip(to: nil, pet: companion(of: a)); t.leaving = true
        begin(a, t)
        e.perform(.wave)
        // Whoever stands close waves back
        for o in present where o !== e && o.perch == e.perch && !o.controlled && o.height == 0 && o.action != .nap && abs(o.x - e.x) < 130 { cues.append((o, .wave, .random(in: 0.4...0.9))) }
    }

    func remove(_ a: Actor) {
        a.layer.removeFromSuperlayer(); a.shadow.removeFromSuperlayer()
        actors.removeAll { $0 === a }
        refreshPets()
    }

    /// Out of sight above the screen, off to one side
    func sky(near x: Double) -> Vec {
        let w = (ground.maxX - ground.minX) / k, side: Double = x > (ground.minX + ground.maxX) / 2 / k ? 1 : -1
        return Vec(x: x + side * .random(in: 0.02...0.25) * w, y: min(ceiling, ground.y + 1200) / k + 45)
    }

    func refreshPets() { setPets(wantedPets) }
}
