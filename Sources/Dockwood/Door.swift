import AppKit

/// An old oak door in a stone arch. It rises out of the ground, opens inwards onto a small timbered passage,
/// and sinks back once whoever went through has closed it behind them.
/// Two layers: the passage is behind the characters inside, the leaf and the stones are in front of them.
final class Door {
    static let size = CGSize(width: 96, height: 102)
    /// Elf units, like the characters
    var x: Double
    let perch: Int?
    var lastY: Double?
    private let back = CALayer(), front = CALayer(), passage = CALayer(), surround = CALayer(), leaf = CALayer(), shade = CALayer()
    /// Look of the wood; the same on both ends of a trip
    let style: Int
    static let styles = 3
    /// Somebody knocked (or is coming from inside)
    var unlocked: Bool
    var closing = false
    private var rise = 0.0, open = 0.0, openV = 0.0, time = 0.0

    /// Out of the ground, standing still
    var isUp: Bool { rise >= 1 }
    /// Wide enough to walk through
    var isOpen: Bool { open > 0.82 && !closing }
    var isShut: Bool { open < 0.05 }
    var layers: [CALayer] { [back, front] }

    // Opening in the stones
    private static let hole = CGRect(x: 21, y: 4, width: 54, height: 81)

    init(at x: Double, perch: Int?, style: Int, unlocked: Bool = false, weather: Weather, scale: Double) {
        self.x = x; self.perch = perch; self.style = style; self.unlocked = unlocked
        let w = Self.size.width, h = Self.size.height
        func image(_ w: Double, _ h: Double, _ body: (CGContext) -> Void) -> CGImage {
            let c = CGContext(data: nil, width: Int(w * scale), height: Int(h * scale), bitsPerComponent: 8, bytesPerRow: 0, space: Palette.space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            c.scaleBy(x: scale, y: scale); c.setLineCap(.round); c.setLineJoin(.round); body(c)
            return c.makeImage()!
        }
        for (l, z) in [(back, 2.0), (front, 3.5)] { // characters inside are at 3, everybody else is at 4 and up
            l.bounds = CGRect(origin: .zero, size: Self.size); l.anchorPoint = CGPoint(x: 0.5, y: 0); l.zPosition = z
            l.masksToBounds = true // still below the ground
        }
        var dice = Dice(seed: UInt64(style * 77 + 5))
        passage.contents = image(w, h) { Self.passage($0) }
        surround.contents = image(w, h) { Self.surround($0, weather, &dice) }
        let box = Self.hole
        leaf.contents = image(box.width, box.height) { Self.leaf($0, style, &dice) }
        shade.contents = image(box.width, box.height) { c in c.addPath(Self.arch(CGRect(origin: .zero, size: box.size))); c.setFillColor(rgb(0x120A05)); c.fillPath() }
        leaf.anchorPoint = .zero; leaf.bounds = CGRect(origin: .zero, size: box.size); shade.frame = leaf.bounds
        leaf.addSublayer(shade)
        for l in [passage, surround] { l.anchorPoint = .zero; l.bounds = CGRect(origin: .zero, size: Self.size) }
        back.addSublayer(passage); front.addSublayer(leaf); front.addSublayer(surround)
        update(0)
    }

    func move(to p: CGPoint, hidden: Bool) { for l in layers { l.position = p; l.isHidden = hidden } }
    func remove() { layers.forEach { $0.removeFromSuperlayer() } }

    /// Returns false once it is gone
    @discardableResult
    func update(_ dt: Double) -> Bool {
        time += dt
        let sinking = closing && isShut
        rise = max(0, min(1, rise + (sinking ? -dt / 0.75 : dt / 0.8)))
        // Heavy: slow to get going, and it knocks against the frame when it falls shut
        let want = !closing && unlocked && isUp ? 1.0 : 0
        openV += ((want - open) * 46 - openV * (want > 0 ? 11.5 : 10)) * dt; open += openV * dt
        if open < 0 { open = 0; openV = abs(openV) * 0.25 }
        let up = sinking ? rise * rise * (3 - 2 * rise) : 1 - pow(1 - rise, 2.4)
        let moving = rise > 0 && rise < 1 ? 1.0 : 0
        let at = CGPoint(x: sin(time * 47) * 0.5 * moving, y: -(1 - up) * (Self.size.height + 2))
        passage.position = at; surround.position = at
        leaf.position = CGPoint(x: at.x + Self.hole.minX, y: at.y + Self.hole.minY)
        let a = min(1.05, open) * 1.36 // swings away from the viewer around the left hinge
        leaf.setAffineTransform(CGAffineTransform(a: cos(a), b: sin(a) * 0.07, c: 0, d: 1 - sin(a) * 0.03, tx: 0, ty: 0))
        shade.opacity = Float(sin(a) * 0.5)
        return !(sinking && rise <= 0)
    }

    // MARK: Artwork

    /// Same door every time for the same style
    private struct Dice: RandomNumberGenerator {
        var seed: UInt64
        mutating func next() -> UInt64 { seed = seed &* 6364136223846793005 &+ 1442695040888963407; var z = seed; z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9; return z ^ (z >> 27) }
    }

    private static func arch(_ b: CGRect) -> CGPath {
        let p = CGMutablePath(), r = b.width / 2
        p.move(to: b.origin); p.addLine(to: CGPoint(x: b.minX, y: b.maxY - r))
        p.addArc(center: CGPoint(x: b.midX, y: b.maxY - r), radius: r, startAngle: .pi, endAngle: 0, clockwise: true)
        p.addLine(to: CGPoint(x: b.maxX, y: b.minY)); p.closeSubpath()
        return p
    }

    private static func fill(_ c: CGContext, _ p: CGPath, _ colors: [CGColor], _ a: CGPoint, _ b: CGPoint) {
        c.saveGState(); c.addPath(p); c.clip()
        c.drawLinearGradient(Palette.gradient(colors), start: a, end: b, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        c.restoreGState()
    }
    private static func line(_ c: CGContext, _ pts: [CGPoint], _ k: CGColor, _ w: Double) { c.addLines(between: pts); c.setStrokeColor(k); c.setLineWidth(w); c.strokePath() }
    private static func dot(_ c: CGContext, _ x: Double, _ y: Double, _ rx: Double, _ ry: Double, _ k: CGColor) { c.setFillColor(k); c.fillEllipse(in: CGRect(x: x - rx, y: y - ry, width: rx * 2, height: ry * 2)) }

    /// A low timbered corridor with a lamp at the far end
    private static func passage(_ c: CGContext) {
        let way = arch(hole), far = CGRect(x: 39, y: 23, width: 19, height: 30)
        func p(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x, y: y) }
        c.saveGState(); c.addPath(way); c.clip()
        fill(c, way, [rgb(0x2B1B11), rgb(0x4B3120)], p(48, 84), p(48, 20))
        // Floor boards running into the distance
        let floor = CGMutablePath(); floor.addLines(between: [p(18, 3), p(78, 3), p(58, 23), p(39, 23)]); floor.closeSubpath()
        fill(c, floor, [rgb(0x8A6440), rgb(0x553720)], p(48, 3), p(48, 23))
        for i in 0...6 { let t = Double(i) / 6; line(c, [p(18 + 60 * t, 3), p(39 + 19 * t, 23)], rgb(0x2C1A0E, 0.6), 0.7) }
        for y in [7.0, 12, 16.5, 20] { line(c, [p(18, y), p(78, y)], rgb(0x2C1A0E, 0.16), 0.5) }
        // Wall boards and a beam
        for t in [0.2, 0.42, 0.64, 0.86] {
            line(c, [p(21, 4 + 76 * t), p(39, 23 + 30 * t)], rgb(0x1A0F08, 0.55), 0.7); line(c, [p(75, 4 + 76 * t), p(58, 23 + 30 * t)], rgb(0x1A0F08, 0.55), 0.7)
        }
        for s in [0.35, 0.72] { let l = mix(21, 39, s), r = mix(75, 58, s), b = mix(4, 23, s), t = mix(76, 53, s); line(c, [p(l, b), p(l, t), p(r, t), p(r, b)], rgb(0x6A4728, 0.85), mix(2.6, 1.6, s)) }
        fill(c, CGPath(rect: far, transform: nil), [rgb(0x7A5533), rgb(0x4D321D)], p(48, 46), p(48, 23))
        // Lamplight, just enough to see the corridor
        c.drawRadialGradient(Palette.gradient([rgb(0xFFD596, 0.62), rgb(0xE79A4C, 0.2), rgb(0xE79A4C, 0)]), startCenter: p(48.5, 44), startRadius: 0, endCenter: p(48.5, 44), endRadius: 30, options: [])
        line(c, [p(48.5, 53), p(48.5, 46.5)], rgb(0x1C130C), 0.7); dot(c, 48.5, 44.2, 1.9, 2.4, rgb(0xFFE6AE)); line(c, [p(46.6, 46.8), p(50.4, 46.8)], rgb(0x1C130C), 1.1)
        // The stones keep the light out near the opening
        c.addPath(way); c.setStrokeColor(rgb(0x0E0703, 0.5)); c.setLineWidth(7); c.strokePath()
        c.restoreGState()
        // Worn doorstep
        let step = CGPath(roundedRect: CGRect(x: 14, y: -3, width: 68, height: 7.5), cornerWidth: 2.4, cornerHeight: 2.4, transform: nil)
        fill(c, step, [rgb(0xBDB5A6), rgb(0x857C6E)], p(48, 5), p(48, 0)); c.addPath(step); c.setStrokeColor(rgb(0x4E473D, 0.8)); c.setLineWidth(0.7); c.strokePath()
    }

    private static func surround(_ c: CGContext, _ weather: Weather, _ dice: inout Dice) {
        func rnd(_ a: Double, _ b: Double) -> Double { Double.random(in: a...b, using: &dice) }
        let r = hole.width / 2, mid = CGPoint(x: hole.midX, y: hole.maxY - r), thick = 11.0
        let wall = CGMutablePath(); wall.addPath(arch(CGRect(x: hole.minX - thick + 0.8, y: -2, width: hole.width + 2 * thick - 1.6, height: hole.maxY + thick - 0.4))); wall.addPath(arch(CGRect(x: hole.minX, y: -4, width: hole.width, height: hole.maxY + 4)))
        c.addPath(wall); c.setFillColor(rgb(0x5E564A)); c.fillPath(using: .evenOdd) // mortar
        /// One hand-cut stone, given by its four corners
        func stone(_ q: [CGPoint]) {
            let m = CGPoint(x: q.map(\.x).reduce(0, +) / 4, y: q.map(\.y).reduce(0, +) / 4)
            let s = q.map { v -> CGPoint in CGPoint(x: m.x + (v.x - m.x) * rnd(0.88, 0.97), y: m.y + (v.y - m.y) * rnd(0.86, 0.96)) }
            let p = CGMutablePath(), start = CGPoint(x: (s[3].x + s[0].x) / 2, y: (s[3].y + s[0].y) / 2)
            p.move(to: start); for i in 0..<4 { p.addArc(tangent1End: s[i], tangent2End: s[(i + 1) % 4], radius: 2.2) }; p.closeSubpath()
            let tone: [(UInt32, UInt32)] = [(0xC9C0B0, 0x948A7A), (0xBBB3A6, 0x877E71), (0xD0C4AE, 0x9C8E78), (0xB4B0A8, 0x7F7A70), (0xC4B5A0, 0x8C7C68)]
            let t = tone.randomElement(using: &dice)!
            fill(c, p, [rgb(t.0), rgb(t.1)], CGPoint(x: m.x - 4, y: m.y + 6), CGPoint(x: m.x + 4, y: m.y - 6))
            c.saveGState(); c.addPath(p); c.clip()
            c.addPath(p); c.setStrokeColor(rgb(0x3F382F, 0.45)); c.setLineWidth(1.1); c.strokePath()
            line(c, [CGPoint(x: s[0].x + 1.6, y: s[1].y - 1.5), CGPoint(x: s[1].x - 2.2, y: s[1].y - 1.4)], rgb(0xFFF8E8, 0.28), 0.9)
            for _ in 0..<5 { dot(c, m.x + rnd(-5, 5), m.y + rnd(-5, 5), rnd(0.25, 0.6), rnd(0.2, 0.45), rgb(0x4B4338, 0.4)) }
            c.restoreGState()
        }
        for left in [true, false] {
            var y = -1.0
            let x0 = left ? hole.minX - thick : hole.maxX, x1 = x0 + thick
            while y < mid.y - 1 {
                var h = rnd(8, 14); if mid.y - y - h < 6 { h = mid.y - y }
                let out = rnd(-0.6, 1.4) // not quite flush
                let a = left ? x0 - out : x0, b = left ? x1 : x1 + out
                stone([CGPoint(x: a, y: y), CGPoint(x: a, y: y + h), CGPoint(x: b, y: y + h), CGPoint(x: b, y: y)]); y += h
            }
        }
        var cuts = (0...9).map { Double($0) / 9 * .pi }; for i in 1..<9 { cuts[i] += rnd(-0.05, 0.05) }
        for i in 0..<9 {
            let key = i == 4, o = r + thick + (key ? 3 : rnd(-0.6, 0.9)), n = r - (key ? 0.8 : 0)
            func at(_ a: Double, _ q: Double) -> CGPoint { CGPoint(x: mid.x + cos(a) * q, y: mid.y + sin(a) * q) }
            stone([at(cuts[i + 1], n), at(cuts[i + 1], o), at(cuts[i], o), at(cuts[i], n)])
        }
        c.addPath(arch(CGRect(x: hole.minX, y: -4, width: hole.width, height: hole.maxY + 4))); c.setStrokeColor(rgb(0x2A2119, 0.7)); c.setLineWidth(1); c.strokePath()

        func edge(_ a: Double, _ out: Double) -> CGPoint { CGPoint(x: mid.x + cos(a) * (r + thick + out), y: mid.y + sin(a) * (r + thick + out)) }
        if weather == .snow { // settled on top, thicker in the middle
            let cap = CGMutablePath(), a0 = 0.5, a1 = Double.pi - 0.45
            for i in 0...24 { let t = Double(i) / 24, q = edge(mix(a0, a1, t), 0.3 + 3.9 * sin(t * .pi) + 0.5 * sin(t * 17)); if i == 0 { cap.move(to: q) } else { cap.addLine(to: q) } }
            for i in 0...24 { let t = Double(i) / 24; cap.addLine(to: edge(mix(a1, a0, t), -1.2 - 1.3 * abs(sin(t * 11 + 0.6)) * sin(t * .pi))) }
            cap.closeSubpath()
            fill(c, cap, [rgb(0xFFFFFF), rgb(0xD5E4F4)], CGPoint(x: 48, y: 101), CGPoint(x: 48, y: 88)); c.addPath(cap); c.setStrokeColor(rgb(0x9DB6D2, 0.5)); c.setLineWidth(0.5); c.strokePath()
        } else {
            // Moss in the joints and ivy up one side
            for _ in 0..<7 { let a = rnd(0.5, 2.7), q = edge(a, -1); dot(c, q.x, q.y, rnd(1.6, 3.4), rnd(0.9, 1.5), rgb(0x6F8F45, 0.75)); dot(c, q.x - 0.5, q.y + 0.4, rnd(0.8, 1.6), 0.6, rgb(0xA4BE6C, 0.7)) }
            let fall = weather == .wind, tint: [(UInt32, UInt32)] = fall ? [(0xD98A3A, 0x8F4A22), (0xC9553A, 0x842C22), (0xB59A45, 0x6E5A26)] : [(0x7FAF55, 0x3C6B34), (0x94BF66, 0x4A7D3B), (0x6B9C4C, 0x335E2F)]
            var way: [CGPoint] = (0...9).map { CGPoint(x: 81 + sin(Double($0) * 1.1) * 1.8, y: Double($0) * 6) }
            way += (1...11).map { edge(Double($0) * 0.15, -5 + sin(Double($0)) * 1.5) }
            line(c, way, rgb(0x5A4127, 0.9), 1)
            for (i, q) in way.enumerated() where i > 0 {
                for _ in 0..<(i < 13 ? 3 : 2) {
                    let t = tint.randomElement(using: &dice)!, size = rnd(1.7, 2.9), o = CGPoint(x: q.x + rnd(-4, 4), y: q.y + rnd(-3, 3))
                    c.saveGState(); c.translateBy(x: min(o.x, 92), y: min(o.y, 98)); c.rotate(by: rnd(-0.9, 0.9)); c.scaleBy(x: size, y: size)
                    let l = CGMutablePath(); l.move(to: CGPoint(x: 0, y: -1.3)); l.addQuadCurve(to: CGPoint(x: 1.1, y: 0.4), control: CGPoint(x: 1.1, y: -0.9)); l.addLine(to: CGPoint(x: 0.45, y: 0.35)); l.addLine(to: CGPoint(x: 0, y: 1.3)); l.addLine(to: CGPoint(x: -0.45, y: 0.35)); l.addLine(to: CGPoint(x: -1.1, y: 0.4)); l.addQuadCurve(to: CGPoint(x: 0, y: -1.3), control: CGPoint(x: -1.1, y: -0.9))
                    fill(c, l, [rgb(t.0), rgb(t.1)], CGPoint(x: -0.6, y: 1), CGPoint(x: 0.6, y: -1)); c.addPath(l); c.setStrokeColor(rgb(t.1, 0.9)); c.setLineWidth(0.16); c.strokePath()
                    c.restoreGState()
                }
            }
            if weather == .spring || weather == .blossom {
                for i in stride(from: 2, to: way.count, by: 2) {
                    let q = CGPoint(x: min(way[i].x + rnd(-3, 3), 91), y: min(way[i].y + rnd(-2, 2), 97))
                    for k in 0..<5 { let a = Double(k) * 1.257 + Double(i); dot(c, q.x + cos(a) * 1.5, q.y + sin(a) * 1.5, 1.3, 1.3, rgb(0xC9788F, 0.5)); dot(c, q.x + cos(a) * 1.5, q.y + sin(a) * 1.5, 1.1, 1.1, rgb(0xFBEFF0)) }
                    dot(c, q.x, q.y, 0.8, 0.8, rgb(0xE5B44A))
                }
            }
        }
    }

    private static func leaf(_ c: CGContext, _ style: Int, _ dice: inout Dice) {
        func rnd(_ a: Double, _ b: Double) -> Double { Double.random(in: a...b, using: &dice) }
        let w = hole.width, h = hole.height, p = arch(CGRect(x: 0, y: 0, width: w, height: h))
        let wood: [(UInt32, UInt32, UInt32)] = [(0xB58554, 0x8A5E36, 0x4B2F18), (0x9A7B5C, 0x705540, 0x3A2A1E), (0x8C5A38, 0x623B23, 0x341D10)]
        let t = wood[style % wood.count]
        c.saveGState(); c.addPath(p); c.clip()
        var x = 0.0
        while x < w { // boards of uneven width, each with its own tone and grain
            let b = w - x < 17 ? w - x : rnd(8.5, 12.5), r = CGRect(x: x, y: 0, width: b, height: h)
            fill(c, CGPath(rect: r, transform: nil), [rgb(t.0), rgb(t.1)], CGPoint(x: x, y: h), CGPoint(x: x + 6, y: 0))
            c.setFillColor(rgb(Bool.random(using: &dice) ? 0x2A180B : 0xF6D9AE, rnd(0.02, 0.13))); c.fill(r)
            c.saveGState(); c.clip(to: r)
            for _ in 0..<5 {
                let gx = x + rnd(0.8, b - 0.8), bow = rnd(-1.6, 1.6), q = CGMutablePath()
                q.move(to: CGPoint(x: gx, y: 0)); q.addCurve(to: CGPoint(x: gx + rnd(-0.8, 0.8), y: h), control1: CGPoint(x: gx + bow, y: h * 0.3), control2: CGPoint(x: gx - bow, y: h * 0.65))
                c.addPath(q); c.setStrokeColor(rgb(t.2, rnd(0.14, 0.34))); c.setLineWidth(rnd(0.3, 0.65)); c.strokePath()
            }
            if rnd(0, 1) < 0.55 { let k = CGPoint(x: x + b * 0.5, y: rnd(8, h - 16)); for (q, a) in [(2.1, 0.22), (1.3, 0.4), (0.6, 0.8)] { dot(c, k.x, k.y, q * 0.75, q, rgb(t.2, a)) } }
            c.restoreGState()
            line(c, [CGPoint(x: x, y: 0), CGPoint(x: x, y: h)], rgb(t.2, 0.95), 1); line(c, [CGPoint(x: x + 0.9, y: 0), CGPoint(x: x + 0.9, y: h)], rgb(0xFFE4BC, 0.22), 0.5)
            x += b
        }
        // Scuffed and damp towards the ground
        c.drawLinearGradient(Palette.gradient([rgb(0x1E130A, 0.45), rgb(0x1E130A, 0)]), start: .zero, end: CGPoint(x: 0, y: 17), options: [])
        // Forged straps with curled ends
        for y in [15.0, 50] {
            let s = CGMutablePath(); s.addLines(between: [CGPoint(x: 0, y: y - 2.3), CGPoint(x: 30, y: y - 1.1), CGPoint(x: 35, y: y), CGPoint(x: 30, y: y + 1.1), CGPoint(x: 0, y: y + 2.3)]); s.closeSubpath()
            for d in [1.0, -1] { let k = CGMutablePath(); k.move(to: CGPoint(x: 27, y: y)); k.addCurve(to: CGPoint(x: 30.5, y: y + 5 * d), control1: CGPoint(x: 32, y: y + 1 * d), control2: CGPoint(x: 34, y: y + 5 * d)); c.addPath(k); c.setStrokeColor(rgb(0x26231F)); c.setLineWidth(1.5); c.strokePath() }
            c.saveGState(); c.setShadow(offset: CGSize(width: 0, height: -1), blur: 1.2, color: rgb(0x000000, 0.5)); c.addPath(s); c.setFillColor(rgb(0x33302C)); c.fillPath(); c.restoreGState()
            line(c, [CGPoint(x: 0, y: y + 1.5), CGPoint(x: 29, y: y + 0.6)], rgb(0x8C867C, 0.6), 0.5)
            for nx in [4.5, 14, 23.5] { dot(c, nx, y, 1.15, 1.15, rgb(0x191714)); dot(c, nx - 0.3, y + 0.35, 0.5, 0.5, rgb(0xA19A8E, 0.9)) }
        }
        // Little window with leaded panes
        let pane = CGRect(x: 19, y: 57.5, width: 16, height: 14), glass = arch(pane)
        fill(c, glass, [rgb(0x5D5746), rgb(0xB08A52), rgb(0x6B4F30)], CGPoint(x: 20, y: 72), CGPoint(x: 34, y: 57))
        line(c, [CGPoint(x: 27, y: 57), CGPoint(x: 27, y: 72)], rgb(0x1E1710), 0.9); line(c, [CGPoint(x: 19, y: 63.5), CGPoint(x: 35, y: 63.5)], rgb(0x1E1710), 0.9)
        line(c, [CGPoint(x: 21, y: 60), CGPoint(x: 24.5, y: 62.6)], rgb(0xFFF3D0, 0.35), 0.7)
        c.addPath(glass); c.setStrokeColor(rgb(t.2)); c.setLineWidth(2.3); c.strokePath(); c.addPath(glass); c.setStrokeColor(rgb(t.0, 0.8)); c.setLineWidth(0.7); c.strokePath()
        // Ring handle
        let m = CGPoint(x: 46, y: 36)
        dot(c, m.x, m.y + 2.6, 2.3, 2.3, rgb(0x2B2824)); dot(c, m.x - 0.5, m.y + 3.2, 0.9, 0.8, rgb(0x9A9388, 0.8))
        c.setStrokeColor(rgb(0x1F1C19)); c.setLineWidth(1.6); c.strokeEllipse(in: CGRect(x: m.x - 2.9, y: m.y - 4, width: 5.8, height: 6.2))
        c.setStrokeColor(rgb(0xA39B8D, 0.55)); c.setLineWidth(0.5); c.strokeEllipse(in: CGRect(x: m.x - 3, y: m.y - 3.8, width: 5.8, height: 6))
        c.restoreGState()
        c.addPath(p); c.setStrokeColor(rgb(t.2)); c.setLineWidth(1.2); c.strokePath()
    }
}
