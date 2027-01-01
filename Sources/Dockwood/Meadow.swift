import AppKit

/// Spring on top of the Dock or a window: sprouts come up where the snow has melted, grass thickens, buds open,
/// and every faded flower makes room for a new one
final class Meadow {
    let layer = CALayer()
    private enum Kind { case grass, flower, vine }
    private struct Plant {
        let layer: CALayer, kind: Kind
        var art = 0, frame = -1, x = 0.0, size = 1.0, wait = 0.0, grown = 0.0, growV = 0.0, life = 0.0, bend = 0.0, bendV = 0.0
        var phase = Double.random(in: 0...6), flip = Bool.random()
    }
    private var plants: [Plant] = []
    private var range: ClosedRange<Double>?
    private var clock = Double.random(in: 0...60), turn = 0, asleep = true
    private let size: Double

    init(size: Double) { self.size = size; layer.isHidden = true }

    /// Keeps what is already there when the Dock gets a little wider or narrower
    private func fit(_ g: Ground) {
        let a = g.minX + 12, b = g.maxX - 12
        guard b - a > 40 else { return }
        if let r = range, r.lowerBound < b, r.upperBound > a {
            guard r.lowerBound != a || r.upperBound != b else { return }
            plants.removeAll { if $0.x >= a && $0.x <= b { return false }; $0.layer.removeFromSuperlayer(); return true }
            if r.lowerBound > a { sow(a, r.lowerBound) }
            if r.upperBound < b { sow(r.upperBound, b) }
        } else {
            plants.forEach { $0.layer.removeFromSuperlayer() }; plants = []
            sow(a, b)
        }
        range = a...b
    }

    private func sow(_ a: Double, _ b: Double) {
        func row(_ k: Kind, _ gap: ClosedRange<Double>, _ wait: ClosedRange<Double>) {
            var x = a + .random(in: 0...gap.upperBound) * 0.5
            while x < b {
                var p = Plant(layer: CALayer(), kind: k)
                p.layer.anchorPoint = CGPoint(x: 0.5, y: k == .vine ? 1 : 0); p.layer.isHidden = true
                p.x = x; p.wait = .random(in: wait)
                renew(&p)
                layer.addSublayer(p.layer); plants.append(p)
                x += .random(in: gap)
            }
        }
        row(.vine, 38...150, 12...60)
        row(.flower, 16...62, 7...55)
        row(.grass, 8...17, 0...16)
    }

    private func renew(_ p: inout Plant) {
        let list = p.kind == .grass ? Art.grass : p.kind == .vine ? Art.vines : Art.flowers
        p.art = .random(in: list.indices); p.frame = -1
        p.size = size * (p.kind == .grass ? .random(in: 0.7...1.15) : .random(in: 0.75...1.1))
        p.life = p.kind == .flower ? .random(in: 70...210) : .infinity
    }

    func update(_ dt: Double, active: Bool, ground g: Ground, snow: (Double) -> Double, edge: (Double) -> Double) {
        if !active && asleep { return }
        if active { asleep = false; layer.isHidden = false; fit(g) }
        clock += dt
        // Swaying is slow, so a quarter of the plants per frame will do
        turn = (turn + 1) % 4
        let step = min(0.2, dt * 4)
        var left = false
        for i in plants.indices {
            if plants[i].grown > 0.01 { left = true }
            guard i % 4 == turn else { continue }
            var p = plants[i]
            p.wait -= step
            if p.grown > 0.9 { p.life -= step }
            let on = active && p.wait < 0 && p.life > 0 && snow(p.x) < 2.2
            let w = on ? (p.kind == .grass ? 1.5 : 0.85) : active ? 1.2 : 2.2
            for _ in 0..<4 { let h = step / 4; p.growV += (w * w * ((on ? 1 : 0) - p.grown) - 2 * 0.78 * w * p.growV) * h; p.grown = max(0, p.grown + p.growV * h) }
            if p.life <= 0, p.grown < 0.03 { renew(&p); p.wait = .random(in: 2...18); p.grown = 0; p.growV = 0 } // and something new comes up
            for _ in 0..<4 { let h = step / 4; p.bendV += (-p.bend * 60 - p.bendV * 7) * h; p.bend += p.bendV * h }
            p.layer.isHidden = p.grown < 0.02
            if !p.layer.isHidden { draw(&p, g, edge) }
            plants[i] = p
        }
        if !active, !left { asleep = true; layer.isHidden = true }
    }

    private func draw(_ p: inout Plant, _ g: Ground, _ edge: (Double) -> Double) {
        let list = p.kind == .grass ? Art.grass : p.kind == .vine ? Art.vines : Art.flowers, a = list[p.art], n = a.count
        // Sprout, bud, half open, open
        let f = p.kind != .flower ? 0 : p.grown < 0.3 ? 0 : p.grown < 0.62 ? 1 : p.grown < 0.85 ? 2 : 3
        if f != p.frame {
            p.frame = f
            p.layer.contents = a[min(f, n - 1)]
            p.layer.bounds = CGRect(origin: .zero, size: p.kind == .vine ? Art.vineBox : Art.box)
        }
        let s = p.size * (p.kind != .flower ? p.grown : f == 0 ? min(1, p.grown / 0.3) * 0.9 : mix(0.45, 1, (p.grown - 0.3) / 0.7))
        let sway = (sin(clock * 1.1 + p.x * 0.02) * 0.05 + sin(clock * 2.3 + p.phase) * 0.025) * (p.kind == .vine ? 0.7 : 1) + p.bend
        p.layer.position = CGPoint(x: p.x, y: g.y - edge(p.x) + (p.kind == .vine ? 1 : -1.5))
        p.layer.setAffineTransform(CGAffineTransform(rotationAngle: -sway).scaledBy(x: p.flip ? -s : s, y: s))
    }

    /// Feet push the stems aside
    func brush(_ x: Double, _ force: Double = 1) {
        guard !asleep else { return }
        for i in plants.indices where plants[i].kind != .vine && abs(plants[i].x - x) < 13 {
            plants[i].bendV += (plants[i].x >= x ? 1 : -1) * 4.2 * force * (1 - abs(plants[i].x - x) / 16)
        }
    }

    func ruffle(_ force: Double) { for i in plants.indices { plants[i].bendV += .random(in: -1...1) * force } }

    /// Water, or a seed that lands here: whatever waits in the soil comes up now
    func nourish(_ x: Double, _ reach: Double) {
        for i in plants.indices where abs(plants[i].x - x) < reach {
            plants[i].wait = min(plants[i].wait, .random(in: -0.1...0.8))
            if plants[i].grown < 0.9 { plants[i].growV += 0.28 }
            if plants[i].life < 30 { plants[i].life += 60 }
        }
    }

    // MARK: Artwork

    enum Art {
        static let box = CGSize(width: 40, height: 44), vineBox = CGSize(width: 30, height: 34)

        private static func image(_ s: CGSize, _ body: (CGContext) -> Void) -> CGImage {
            let k = 2.5, c = CGContext(data: nil, width: Int(s.width * k), height: Int(s.height * k), bitsPerComponent: 8, bytesPerRow: 0, space: Palette.space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            c.scaleBy(x: k, y: k); c.setLineCap(.round); c.setLineJoin(.round); c.translateBy(x: s.width / 2, y: 1); body(c)
            return c.makeImage()!
        }
        private static func fill(_ c: CGContext, _ p: CGPath, _ a: UInt32, _ b: UInt32, _ from: CGPoint, _ to: CGPoint, line: CGColor? = nil) {
            c.saveGState(); c.addPath(p); c.clip()
            c.drawLinearGradient(Palette.gradient([rgb(a), rgb(b)]), start: from, end: to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
            c.restoreGState()
            if let line { c.addPath(p); c.setStrokeColor(line); c.setLineWidth(0.5); c.strokePath() }
        }
        /// Tapered blade from the ground to its tip
        private static func blade(_ c: CGContext, _ x: Double, _ tip: CGPoint, _ w: Double, _ a: UInt32, _ b: UInt32) {
            let p = CGMutablePath(), m = CGPoint(x: x + (tip.x - x) * 0.25, y: tip.y * 0.62)
            p.move(to: CGPoint(x: x - w, y: 0)); p.addQuadCurve(to: tip, control: CGPoint(x: m.x - w * 0.9, y: m.y)); p.addQuadCurve(to: CGPoint(x: x + w, y: 0), control: CGPoint(x: m.x + w * 0.9, y: m.y)); p.closeSubpath()
            fill(c, p, a, b, CGPoint(x: 0, y: tip.y), .zero, line: rgb(0x2F6B2C, 0.35))
        }
        private static func stem(_ c: CGContext, to t: CGPoint, lean: Double = 1.5) {
            c.move(to: .zero); c.addQuadCurve(to: t, control: CGPoint(x: t.x + lean, y: t.y * 0.55)); c.setStrokeColor(rgb(0x3F7E35)); c.setLineWidth(1.9); c.strokePath()
            c.move(to: .zero); c.addQuadCurve(to: t, control: CGPoint(x: t.x + lean, y: t.y * 0.55)); c.setStrokeColor(rgb(0x7FBF58)); c.setLineWidth(1); c.strokePath()
        }
        private static func leaf(_ c: CGContext, _ o: CGPoint, _ angle: Double, _ l: Double, _ w: Double, _ a: UInt32 = 0xA4DB74, _ b: UInt32 = 0x4E9A45) {
            c.saveGState(); c.translateBy(x: o.x, y: o.y); c.rotate(by: angle)
            let p = CGMutablePath()
            p.move(to: .zero); p.addQuadCurve(to: CGPoint(x: l, y: 0), control: CGPoint(x: l * 0.45, y: w)); p.addQuadCurve(to: .zero, control: CGPoint(x: l * 0.45, y: -w))
            fill(c, p, a, b, CGPoint(x: 0, y: w), CGPoint(x: 0, y: -w), line: rgb(0x2F6B2C, 0.45))
            c.move(to: CGPoint(x: l * 0.12, y: 0)); c.addLine(to: CGPoint(x: l * 0.8, y: 0)); c.setStrokeColor(rgb(0xE8F8C0, 0.6)); c.setLineWidth(0.4); c.strokePath()
            c.restoreGState()
        }
        private static func dot(_ c: CGContext, _ x: Double, _ y: Double, _ rx: Double, _ ry: Double, _ col: CGColor) { c.setFillColor(col); c.fillEllipse(in: CGRect(x: x - rx, y: y - ry, width: rx * 2, height: ry * 2)) }

        static let grass: [[CGImage]] = (0..<7).map { v in
            [image(box) { c in
                if v == 6 { // clover
                    for (x, y) in [(-5.0, 6.0), (0.5, 9.5), (6, 5.5)] {
                        c.move(to: CGPoint(x: x * 0.3, y: 0)); c.addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: x * 0.4, y: y * 0.7)); c.setStrokeColor(rgb(0x5FA548)); c.setLineWidth(0.9); c.strokePath()
                        for a in [0.5, 2.6, 4.7] { dot(c, x + cos(a) * 1.9, y + sin(a) * 1.6, 2, 1.7, rgb(0x3E8A3C)); dot(c, x + cos(a) * 1.9, y + sin(a) * 1.6, 1.6, 1.35, rgb(0x86CC63)) }
                    }
                    return
                }
                var r = SystemRandomNumberGenerator()
                for _ in 0..<(5 + v % 3) {
                    let x = Double.random(in: -6...6, using: &r), h = Double.random(in: 6...14, using: &r)
                    let (a, b): (UInt32, UInt32) = [(0xB9E67E, 0x5AA546), (0x9BD86B, 0x3F8F3F), (0xD2EE8E, 0x74B54C)].randomElement(using: &r)!
                    blade(c, x, CGPoint(x: x + Double.random(in: -5...5, using: &r) + x * 0.4, y: h), 1.15, a, b)
                }
            }]
        }

        private static let sprout = image(box) { c in
            stem(c, to: CGPoint(x: 0, y: 6.5), lean: 0.6)
            leaf(c, CGPoint(x: 0, y: 6), 0.55, 6, 2.6, 0xD3F29A, 0x7CC257); leaf(c, CGPoint(x: 0, y: 6), .pi - 0.55, 6, 2.6, 0xC4EA8A, 0x6DB84E)
        }

        /// Sprout, then the same flower at three stages of opening
        static let flowers: [[CGImage]] = {
            func stages(_ f: @escaping (CGContext, Double) -> Void) -> [CGImage] { [sprout] + [0.12, 0.55, 1].map { o in image(box) { f($0, o) } } }
            var out: [[CGImage]] = []
            for (a, b) in [(0xFF8A80, 0xD93A4C), (0xFFE079, 0xF0A527), (0xFFB6D2, 0xE7679B), (0xCDB2F7, 0x8A5FCB)] as [(UInt32, UInt32)] { out.append(stages { c, o in // tulips
                stem(c, to: CGPoint(x: 0.5, y: 19)); leaf(c, CGPoint(x: 0, y: 1), 1.05, 15, 3); leaf(c, CGPoint(x: 0, y: 1), 2.0, 13, 2.8)
                let w = 3 + 2.6 * o, p = CGMutablePath(), y = 18.0
                p.move(to: CGPoint(x: 0.5, y: y)); p.addCurve(to: CGPoint(x: 0.5 + w * 0.95, y: y + 11), control1: CGPoint(x: w + 2, y: y), control2: CGPoint(x: w + 1.6, y: y + 6))
                p.addLine(to: CGPoint(x: 0.5 + w * 0.42, y: y + 11 - 3.2 * o)); p.addLine(to: CGPoint(x: 0.5, y: y + 11.8)); p.addLine(to: CGPoint(x: 0.5 - w * 0.42, y: y + 11 - 3.2 * o)); p.addLine(to: CGPoint(x: 0.5 - w * 0.95, y: y + 11))
                p.addCurve(to: CGPoint(x: 0.5, y: y), control1: CGPoint(x: -w - 0.6, y: y + 6), control2: CGPoint(x: -w - 1, y: y)); p.closeSubpath()
                fill(c, p, a, b, CGPoint(x: -3, y: y + 12), CGPoint(x: 3, y: y), line: rgb(b, 0.9))
                c.move(to: CGPoint(x: -w * 0.35, y: y + 3)); c.addQuadCurve(to: CGPoint(x: -w * 0.3, y: y + 8), control: CGPoint(x: -w * 0.7, y: y + 5.5)); c.setStrokeColor(rgb(0xFFFFFF, 0.55)); c.setLineWidth(1); c.strokePath()
            }) }
            func daisy(_ petal: UInt32, _ edge: UInt32, _ eye: UInt32, _ n: Int, _ h: Double, _ r: Double) { out.append(stages { c, o in
                stem(c, to: CGPoint(x: -0.5, y: h), lean: -2); leaf(c, CGPoint(x: 0, y: 2), 0.7, 9, 2.6); leaf(c, CGPoint(x: -0.6, y: h * 0.4), 2.5, 7, 2.2)
                c.saveGState(); c.translateBy(x: -0.5, y: h + 1); c.scaleBy(x: 1, y: 0.9)
                let l = r * (0.35 + 0.65 * o), spread = 0.35 + 0.65 * o // petals fan out from straight up
                for i in 0..<n {
                    let t = Double(i) / Double(n) * 2 * .pi, a = .pi / 2 + (t <= .pi ? t : t - 2 * .pi) * spread
                    c.saveGState(); c.rotate(by: a)
                    let w = r * 0.27
                    dot(c, l * 0.62, 0, l * 0.48, w, rgb(edge, 0.9)); dot(c, l * 0.62, 0, l * 0.43, w * 0.78, rgb(petal))
                    c.restoreGState()
                }
                dot(c, 0, 0, r * 0.34, r * 0.34, rgb(0xB8761A)); dot(c, 0, 0, r * 0.28, r * 0.28, rgb(eye)); dot(c, -0.5, 0.6, 0.8, 0.7, rgb(0xFFFFFF, 0.6))
                c.restoreGState()
            }) }
            daisy(0xFFFFFF, 0xA9B9CC, 0xFFD146, 11, 15, 7); daisy(0xFFD6E4, 0xE58BAE, 0xFFE07A, 9, 12, 6); daisy(0xBFDCFF, 0x6C9BDD, 0xFFF0A0, 6, 11, 5.6); daisy(0xFFE46B, 0xE2A01E, 0xE98A2A, 14, 13, 6.2)
            out.append(stages { c, o in // bluebells
                stem(c, to: CGPoint(x: 5, y: 21), lean: -6); leaf(c, CGPoint(x: 0, y: 0), 1.15, 15, 2); leaf(c, CGPoint(x: 0, y: 0), 2.1, 13, 2)
                for (x, y, s) in [(-1.6, 12.5, 1.1), (0.4, 16.5, 1), (3.8, 19.6, 0.9), (7.4, 20.4, 0.75)] {
                    c.saveGState(); c.translateBy(x: x + 1, y: y); c.scaleBy(x: s * (0.6 + 0.4 * o), y: s * (0.7 + 0.3 * o)); c.rotate(by: 0.25)
                    let p = CGMutablePath()
                    p.move(to: CGPoint(x: 0, y: 1)); p.addCurve(to: CGPoint(x: 3.4, y: -6), control1: CGPoint(x: 3, y: 0.6), control2: CGPoint(x: 2, y: -4)); p.addLine(to: CGPoint(x: 1.4, y: -5)); p.addLine(to: CGPoint(x: 0, y: -6.4)); p.addLine(to: CGPoint(x: -1.4, y: -5)); p.addLine(to: CGPoint(x: -3.4, y: -6)); p.addCurve(to: CGPoint(x: 0, y: 1), control1: CGPoint(x: -2, y: -4), control2: CGPoint(x: -3, y: 0.6))
                    fill(c, p, 0xB4C2FF, 0x5B72D8, CGPoint(x: -2, y: 1), CGPoint(x: 2, y: -6), line: rgb(0x3A4DA8, 0.7))
                    c.restoreGState()
                }
            })
            out.append(stages { c, o in // dandelion clock
                stem(c, to: CGPoint(x: 1, y: 20), lean: 3); leaf(c, CGPoint(x: 0, y: 0), 0.5, 10, 2.4); leaf(c, CGPoint(x: 0, y: 0), 2.6, 10, 2.4)
                let m = CGPoint(x: 1, y: 22.5), r = 2.5 + 5.5 * o
                dot(c, m.x, m.y, r, r, rgb(0xF4F8FF, 0.45))
                for i in 0..<26 {
                    let a = Double(i) * 2.4, l = r * (i % 2 == 0 ? 1 : 0.68), q = CGPoint(x: m.x + cos(a) * l, y: m.y + sin(a) * l)
                    c.move(to: m); c.addLine(to: q); c.setStrokeColor(rgb(0xAEBACB, 0.7)); c.setLineWidth(0.35); c.strokePath()
                    dot(c, q.x, q.y, 1, 1, rgb(0xFFFFFF, 0.9))
                }
                dot(c, m.x, m.y, 1.3, 1.3, rgb(0x9A8A55))
            })
            return out
        }()

        static let vines: [[CGImage]] = (0..<4).map { v in
            [image(vineBox) { c in
                let top = vineBox.height - 1, long = [14.0, 28, 20, 24][v], bow = [3.0, -4, 4, -3][v]
                func at(_ t: Double) -> CGPoint { CGPoint(x: sin(t * 3) * bow, y: top - t * long) }
                c.move(to: at(0)); for i in 1...12 { c.addLine(to: at(Double(i) / 12)) }
                c.setStrokeColor(rgb(0x4E8F3C)); c.setLineWidth(1.3); c.strokePath()
                var t = 0.1, s = 1.0
                while t < 1 { let o = at(t); leaf(c, o, s > 0 ? -0.5 : .pi + 0.5, 7.5 * (1 - t * 0.4), 2.9 * (1 - t * 0.35)); t += 4.6 / long; s = -s }
                leaf(c, at(1), -.pi / 2, 5, 2)
                for t in v == 1 ? [0.35, 0.8] : v == 2 ? [0.55] : [] {
                    let o = at(t)
                    for i in 0..<5 { let a = Double(i) * 1.257 + 0.4; dot(c, o.x + cos(a) * 1.9, o.y + sin(a) * 1.9, 1.7, 1.7, rgb(0xC9627F, 0.5)); dot(c, o.x + cos(a) * 1.9, o.y + sin(a) * 1.9, 1.4, 1.4, rgb(0xFFF2F6)) }
                    dot(c, o.x, o.y, 1, 1, rgb(0xFFD255))
                }
            }]
        }

        /// A single dandelion seed on its parachute
        static func seed(_ c: CGContext) { // 24 x 24, centred
            c.setStrokeColor(rgb(0x8C98A8, 0.9)); c.setLineWidth(0.7)
            c.move(to: CGPoint(x: 0, y: -8)); c.addLine(to: CGPoint(x: 0, y: 2)); c.strokePath()
            for i in -4...4 {
                let a = Double(i) * 0.3, q = CGPoint(x: sin(a) * 8.5, y: 2 + cos(a) * 6.5)
                c.move(to: CGPoint(x: 0, y: 2)); c.addLine(to: q); c.setStrokeColor(rgb(0x9AA8BA, 0.75)); c.setLineWidth(0.5); c.strokePath()
                dot(c, q.x, q.y, 1.3, 1.1, rgb(0xB4C0D0, 0.8)); dot(c, q.x, q.y, 1, 0.85, rgb(0xFFFFFF))
            }
            dot(c, 0, -8.6, 1, 2, rgb(0x7D6436))
        }
    }
}
