import AppKit

/// Trees behind the characters, whatever the weather. Each one keeps its place, size and branches;
/// the season changes its leaves, one tree after the other.
final class Grove {
    let layer = CALayer()
    /// Small trees near the ends of a window, or a whole row along the Dock
    private let small: Bool
    private var scale = 2.0

    private final class Tree {
        let art: TreeArt, holder = CALayer(), back = CALayer(), wood = CALayer(), front = CALayer(), snow = CALayer()
        var x: Double, wait: Double, grown = 0.0, growV = 0.0, leaving = false, dressed: Weather?, change = 0.0, white = 0.0
        var bend = 0.0, bendV = 0.0, faint = 0.0, phase = Double.random(in: 0...6)
        init(_ kind: TreeKind, _ size: Double, _ x: Double, scale: Double, wait: Double) { art = TreeArt(kind, size: size, scale: scale); self.x = x; self.wait = wait }
    }
    private var trees: [Tree] = []
    private struct Bit { let layer = CALayer(); var kind = Weather.none, x = 0.0, y = 0.0, vx = 0.0, vy = 0.0, life = 0.0, age = 0.0, phase = 0.0, d = 0.0 }
    private var bits: [Bit] = []
    private var range: ClosedRange<Double>?, sown = Trees.off
    private var clock = Double.random(in: 0...100), since = 0.0, drop = 1.0, skip = false

    init(small: Bool) {
        self.small = small
        layer.isHidden = true
        bits = (0..<(small ? 5 : 22)).map { _ in let b = Bit(); b.layer.isHidden = true; b.layer.zPosition = 50; layer.addSublayer(b.layer); return b }
    }

    func setScale(_ s: Double) { scale = s }
    var count: Int { trees.filter { !$0.leaving }.count }

    // MARK: Planting

    private func plant(_ kind: TreeKind, _ size: Double, _ x: Double, wait: Double) {
        let t = Tree(kind, size, x, scale: scale, wait: wait), b = CGSize(width: kind.box.width * size, height: kind.box.height * size)
        t.holder.bounds = CGRect(origin: .zero, size: b); t.holder.anchorPoint = CGPoint(x: 0.5, y: 3 / kind.box.height)
        for l in [t.back, t.wood, t.front, t.snow] { l.bounds = t.holder.bounds; l.anchorPoint = t.holder.anchorPoint; l.position = CGPoint(x: b.width / 2, y: 3 * size); t.holder.addSublayer(l) }
        t.snow.opacity = 0; t.holder.isHidden = true
        t.holder.zPosition = 20 - size * 10 // small ones stand in front
        layer.addSublayer(t.holder); trees.append(t)
    }

    /// Keeps the trees that still fit when the ground gets a little wider or narrower
    private func sow(_ g: Ground, _ amount: Trees) {
        let a = g.minX + 24, b = g.maxX - 24
        let close = range.map { abs($0.lowerBound - a) < 160 && abs($0.upperBound - b) < 160 } ?? false
        if let r = range, close, sown == amount {
            guard r != a...max(a, b) else { return }
            range = a...max(a, b)
            if small { // they stay near the ends while the window is resized
                for t in trees { t.x = a + (t.x - r.lowerBound) / max(1, r.upperBound - r.lowerBound) * (b - a) }
                return
            }
            for t in trees where t.x < a || t.x > b { t.leaving = true }
            // Something new where the Dock has grown
            let stay = trees.filter { !$0.leaving }.map(\.x)
            if amount != .off, let first = stay.min(), let last = stay.max() {
                if first - a > 190 { plant(TreeKind.allCases.randomElement()!, .random(in: 0.4...0.9), a + .random(in: 20...60), wait: 1) }
                if b - last > 190 { plant(TreeKind.allCases.randomElement()!, .random(in: 0.4...0.9), b - .random(in: 20...60), wait: 1) }
            }
            return
        }
        trees.forEach { $0.leaving = true }
        sown = amount; range = a...max(a, b)
        guard amount != .off, b - a > 120 else { return }
        if small {
            guard b - a > 250 else { return }
            let left = Bool.random(), w = b - a
            func one(_ x: Double) { plant([.shrub, .fir, .cherry, .birch, .oak].randomElement()!, .random(in: 0.32...0.44), x, wait: .random(in: 0.3...2)) }
            one(a + w * (left ? .random(in: 0.02...0.1) : .random(in: 0.9...0.98)))
            if w > 700 || amount == .many { one(a + w * (left ? .random(in: 0.88...0.98) : .random(in: 0.02...0.12))) }
            return
        }
        // Tall, middling and low take turns in no fixed order, so that the skyline stays uneven
        var bag: [TreeKind] = [], x = a + .random(in: 10...60), last = 0.0
        while x < b - 6 {
            if bag.isEmpty { bag = TreeKind.allCases.shuffled() }
            let k = bag.removeLast(), r = Double.random(in: 0...1)
            var s = r < 0.36 ? Double.random(in: 0.34...0.5) : r < 0.72 ? .random(in: 0.55...0.74) : .random(in: 0.82...1)
            if k == .shrub { s = .random(in: 0.55...1) } else if abs(s - last) < 0.14 { s = s > 0.6 ? s - 0.26 : s + 0.3 }
            last = s
            plant(k, s, x, wait: .random(in: 0...5))
            x += (amount == .many ? .random(in: 42...120) : .random(in: 95...215)) + 26 * s
        }
    }

    // MARK: Per frame

    func update(_ dt: Double, active: Bool, weather: Weather, amount: Trees, ground g: Ground, cursor: CGPoint?, snow: (Double) -> Double, edge: (Double) -> Double) {
        if active { sow(g, amount); layer.isHidden = false } else if layer.isHidden { return }
        clock += dt; since += dt
        // Trees move slowly: half the frames are enough, and only one is redrawn at a time
        skip.toggle()
        guard !skip else { return }
        let step = min(since, 0.1); since = 0
        var drew = false, left = false
        let wind = weather == .storm ? 1.0 : weather == .wind ? 0.72 : weather.isWet ? 0.3 : 0.2
        let gust = weather == .wind || weather == .storm ? 0.5 + 0.35 * sin(clock * 0.7) + 0.2 * sin(clock * 1.9) : 0
        for t in trees {
            t.wait -= step
            if t.dressed == nil, t.wait < 0, active, !t.leaving, !drew { t.wood.contents = t.art.wood(); dress(t, weather, 0); drew = true }
            if let d = t.dressed, d != weather {
                if t.change <= 0 { t.change = .random(in: 0.3...7) } // not all on the same day
                t.change -= step
                if t.change <= 0, !drew { dress(t, weather, 2.6); drew = true }
            }
            let on = active && !t.leaving && t.dressed != nil
            for _ in 0..<3 { let h = step / 3; t.growV += (3.2 * ((on ? 1 : 0) - t.grown) - 2.7 * t.growV) * h; t.grown = max(0, t.grown + t.growV * h) }
            t.holder.isHidden = t.grown < 0.02
            if !t.holder.isHidden { left = true }
            guard !t.holder.isHidden else { continue }
            // White within a minute of snowfall; bare branches stay white until the leaves come
            t.white = max(0, min(1, t.white + step * (weather == .snow ? 1 / 45.0 : weather.isWet || weather == .spring ? -1 / 6.0 : -1 / 10.0)))
            if t.white > 0 || t.snow.opacity > 0 {
                if t.white > 0, t.snow.contents == nil, !drew { t.snow.contents = t.art.snow(); drew = true }
                t.snow.opacity = Float(min(1, t.white * 1.4))
                if t.white == 0 { t.snow.contents = nil }
            }
            for _ in 0..<3 { let h = step / 3; t.bendV += (-t.bend * 30 - t.bendV * 3) * h; t.bend += t.bendV * h }
            let supple = 1.25 - 0.5 * t.art.size // thin trees give way more
            let sway = (gust * 0.075 + sin(clock * 0.9 + t.phase) * 0.022 * (0.4 + wind * 2) + sin(clock * 2.3 + t.phase * 2) * 0.01 * wind * 2) * supple + t.bend
            t.holder.position = CGPoint(x: t.x, y: g.y - edge(t.x) - 1.5)
            t.holder.setAffineTransform(CGAffineTransform(rotationAngle: -sway * 0.6).scaledBy(x: mix(0.55, 1, t.grown) * min(1, t.grown * 1.6), y: t.grown))
            // The crown moves on top of the branches, its two halves not quite together
            let rustle = sin(clock * 3.1 + t.phase) * wind
            t.front.setAffineTransform(CGAffineTransform(a: 1, b: 0, c: sway * 0.35 + rustle * 0.008, d: 1, tx: 0, ty: 0))
            t.back.setAffineTransform(CGAffineTransform(a: 1, b: 0, c: sway * 0.2 - rustle * 0.006, d: 1, tx: 0, ty: 0))
            // See-through while the pointer is on it, so that whatever is behind can be read and clicked
            let over = cursor.map { abs($0.x - t.x) < t.art.reach + 14 && $0.y > g.y - 6 && $0.y < g.y + t.art.height + 12 } ?? false
            t.faint += ((over ? 1 : 0) - t.faint) * min(1, step * 7)
            t.holder.opacity = Float(1 - 0.84 * t.faint)
        }
        trees.removeAll { if $0.leaving, $0.grown < 0.02 { $0.holder.removeFromSuperlayer(); return true }; return false }
        shed(step, active, weather, g, snow, gust)
        if !active, !left { layer.isHidden = true }
    }

    private func dress(_ t: Tree, _ w: Weather, _ fade: Double) {
        let l = t.art.leaves(w)
        t.dressed = w; t.change = 0
        for (layer, image) in [(t.back, l?.back), (t.front, l?.front)] {
            if fade > 0 { let a = CATransition(); a.type = .fade; a.duration = fade; a.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut); layer.add(a, forKey: "season") }
            layer.contents = image
        }
    }

    /// A shake runs through the branches
    func ruffle(_ force: Double) { for t in trees { t.bendV += .random(in: -1...1) * force } }

    // MARK: What falls from the trees

    private func shed(_ dt: Double, _ active: Bool, _ w: Weather, _ g: Ground, _ snow: (Double) -> Double, _ gust: Double) {
        drop -= dt
        let busy = Double(max(1, trees.count)) / 8
        if active, drop <= 0, let t = trees.filter({ $0.grown > 0.9 && $0.dressed == w && $0.faint < 0.1 }).randomElement() {
            let every: Double? = switch w { case .wind: 0.55; case .blossom: 0.7; case .spring: 3; case .snow: 5; case .rain, .storm: 0.5; case .starry: 1.3; default: nil }
            drop = (every ?? 4) / busy * .random(in: 0.5...1.5)
            let evergreen = t.art.kind == .fir
            if every != nil, w == .snow ? t.white > 0.8 : w == .starry || w.isWet || !evergreen, w != .spring || t.art.kind == .cherry { release(t, w, g) }
        }
        for i in bits.indices where bits[i].life > 0 {
            var b = bits[i]
            b.age += dt; b.life -= dt
            let floor = g.y + snow(b.x) + 1
            switch b.kind {
            case .wind, .blossom, .spring:
                if b.y > floor { b.vy += (-26 - b.vy) * 2 * dt; b.vx = (gust * 70 + 6) + sin(b.age * 2.6 + b.phase) * 20; b.x += b.vx * dt; b.y += (b.vy + sin(b.age * 3.4 + b.phase) * 11) * dt }
                else { b.y = floor; b.life = min(b.life, 2.5) }
                b.layer.setAffineTransform(CGAffineTransform(rotationAngle: b.phase + sin(b.age * 2.2 + b.phase) * 0.9).scaledBy(x: 1, y: b.y > floor ? 0.35 + 0.65 * abs(cos(b.age * 2.4 + b.phase)) : 0.4))
            case .starry: b.x += sin(b.age * 0.9 + b.phase) * 10 * dt; b.y += cos(b.age * 0.7 + b.phase * 2) * 8 * dt
            default: b.vy -= (b.kind == .snow ? 190 : 420) * dt; b.x += b.vx * dt; b.y += b.vy * dt; if b.y < floor { b.life = 0 }
            }
            b.layer.position = CGPoint(x: b.x, y: b.y)
            b.layer.opacity = Float(b.kind == .starry ? max(0, sin(b.age * 2.2 + b.phase)) * min(1, b.life) : min(1, b.life, b.age * 4))
            b.layer.isHidden = b.life <= 0
            bits[i] = b
        }
    }

    private func release(_ t: Tree, _ w: Weather, _ g: Ground) {
        let s = t.art, x = t.x + .random(in: -0.8...0.8) * s.reach, y = g.y + s.height * .random(in: 0.45...0.85)
        for n in 0..<(w == .snow ? 5 : 1) {
            guard let i = bits.indices.first(where: { bits[$0].life <= 0 }) else { return }
            var b = bits[i]
            b.kind = w; b.age = 0; b.phase = .random(in: 0...6.28); b.vx = 0; b.vy = 0; b.x = x; b.y = y; b.life = 9
            b.layer.contents = nil; b.layer.backgroundColor = nil; b.layer.shadowOpacity = 0; b.layer.setAffineTransform(.identity); b.layer.cornerRadius = 0
            switch w {
            case .wind, .blossom, .spring: b.d = w == .wind ? .random(in: 7...11) : .random(in: 5...7.5); b.layer.contents = (w == .wind ? Foliage.leafImages : Foliage.petalImages).randomElement()!
            case .starry: b.d = 3; b.life = .random(in: 5...9); b.layer.backgroundColor = rgb(0xFFF3A0); b.layer.cornerRadius = 1.5; b.layer.shadowColor = rgb(0xFFE14D); b.layer.shadowRadius = 4; b.layer.shadowOpacity = 1; b.layer.shadowOffset = .zero
            case .snow: b.d = .random(in: 2...5); b.x += .random(in: -5...5); b.y += Double(n); b.vx = .random(in: -9...9); b.layer.backgroundColor = rgb(0xFAFDFF); b.layer.cornerRadius = b.d / 2
            default: b.d = 2; b.layer.backgroundColor = rgb(0xBFE0F8, 0.9); b.layer.cornerRadius = 1
            }
            b.layer.bounds = CGRect(x: 0, y: 0, width: b.d, height: w.isWet ? 4 : b.d)
            bits[i] = b
        }
        if w == .snow { t.bendV += .random(in: -0.25...0.25) } // the bough springs back
    }
}
