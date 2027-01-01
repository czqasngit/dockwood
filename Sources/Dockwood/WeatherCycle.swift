/// Changes the weather every few minutes. Every kind gets its turn before any comes back.
struct WeatherCycle {
    /// Choices offered in the menu, in minutes; 0 = never
    static let choices = [0, 1, 3, 5, 10, 15, 30, 60]
    static func title(_ minutes: Int) -> String { minutes == 0 ? "Never" : minutes == 1 ? "Every Minute" : minutes == 60 ? "Every Hour" : "Every \(minutes) Minutes" }

    private var bag: [Weather] = [], age = 0.0, current: Weather?

    mutating func next(after w: Weather) -> Weather {
        bag.removeAll { $0 == w }
        if bag.isEmpty { bag = Weather.allCases.filter { $0 != .none && $0 != w }.shuffled() }
        // Some things follow each other naturally: a rainbow after rain, spring after snow
        let natural: Weather? = w.isWet ? .sunny : w == .snow ? .spring : nil
        return bag.remove(at: bag.firstIndex { $0 == natural } ?? 0)
    }

    /// Returns the new weather when it is time. Only time the user can see counts, and "None" stays none.
    /// Choosing a weather by hand starts the wait again.
    mutating func advance(_ seconds: Double, weather: Weather, minutes: Int, visible: Bool, busy: Bool) -> Weather? {
        if weather != current { current = weather; age = 0 }
        guard minutes > 0, weather != .none, visible else { return nil }
        age += seconds
        guard age >= Double(minutes) * 60, !busy else { return nil }
        age = 0
        current = next(after: weather)
        return current
    }

    /// Debug: Dockwood --cycle
    static func check() -> Bool {
        var ok = true
        func expect(_ what: String, _ v: Bool) { print(v ? "ok  " : "FAIL", what); ok = ok && v }
        var c = WeatherCycle(), w = Weather.snow, seen: [(Int, Weather)] = []
        for s in 0..<(60 * 5 * 9 * 20) { if let n = c.advance(1, weather: w, minutes: 5, visible: true, busy: false) { w = n; seen.append((s + 1, n)) } }
        expect("first change after 5 min", seen[0].0 == 300 || seen[0].0 == 301)
        expect("then every 5 min", zip(seen, seen.dropFirst()).allSatisfy { $1.0 - $0.0 == 300 })
        expect("never the same twice, never none", zip(seen, seen.dropFirst()).allSatisfy { $0.1 != $1.1 } && !seen.contains { $0.1 == .none })
        expect("all nine within the first nine", Set(seen.prefix(8).map(\.1) + [.snow]).count == 9)
        func count(_ secs: Int, _ w: Weather, _ m: Int, visible: Bool = true, busy: Bool = false) -> Int { var c = WeatherCycle(), n = 0; for _ in 0..<secs where c.advance(1, weather: w, minutes: m, visible: visible, busy: busy) != nil { n += 1 }; return n }
        expect("never when off, hidden, none or busy", count(4000, .rain, 0) + count(4000, .rain, 5, visible: false) + count(4000, .none, 5) + count(4000, .rain, 5, busy: true) == 0)
        var h = WeatherCycle()
        for _ in 0..<290 { _ = h.advance(1, weather: .rain, minutes: 5, visible: true, busy: false) }
        var early = false
        for _ in 0..<290 { early = early || h.advance(1, weather: .fog, minutes: 5, visible: true, busy: false) != nil }
        expect("choosing by hand restarts the wait", !early)
        return ok
    }
}
