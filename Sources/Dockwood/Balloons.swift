import AppKit

/// A bunch of balloons that lifts somebody off the ground. Filled up one after the other, held by the strings,
/// and let go once they have arrived.
final class Balloons {
    typealias Grip = (x: Double, y: Double)
    let layer = CALayer()
    /// Nobody holds on any more
    private(set) var released = false
    private let size: Double, grip: () -> Grip?
    private let strings = CAShapeLayer()
    private struct Ball { let layer: CALayer, rest: Vec; var at = Vec(), v = Vec(), full = 0.0, fullV = 0.0, phase = Double.random(in: 0...6) }
    private var balls: [Ball] = []
    private var time = 0.0, gone = 0.0, hand = Vec(), started = false

    private static let box = CGSize(width: 32, height: 40)
    private static let colors: [(UInt32, UInt32)] = [(0xF58A80, 0xCF4A55), (0xFFD272, 0xE79A34), (0x8CC5EE, 0x3F80BE), (0xA5D68C, 0x569A50), (0xC9B0EE, 0x8263BE), (0xFFB3C8, 0xDB6C92)]
    private static var images: [String: CGImage] = [:]

    /// `count`: three for a character, one for a pet
    init(size: Double, count: Int, color: Int, scale: Double, grip: @escaping () -> Grip?) {
        self.size = size; self.grip = grip
        layer.zPosition = 15.5 // behind the one flying, like a parachute
        strings.fillColor = nil; strings.strokeColor = rgb(0x6A6258, 0.8); strings.lineWidth = 0.7; strings.contentsScale = scale
        layer.addSublayer(strings)
        let spots = count == 1 ? [Vec(x: 0, y: 40)] : [Vec(x: -12, y: 47), Vec(x: 13, y: 50), Vec(x: 1, y: 65)]
        for (i, s) in spots.enumerated() {
            let l = CALayer()
            l.contents = Self.image((color + i * 2 + color / 6) % Self.colors.count, scale * size)
            l.bounds = CGRect(x: 0, y: 0, width: Self.box.width * size, height: Self.box.height * size); l.anchorPoint = CGPoint(x: 0.5, y: 0)
            layer.addSublayer(l); balls.append(Ball(layer: l, rest: s))
        }
    }

    func release() { released = true }

    /// Returns false once they have drifted out of sight
    func update(_ dt: Double, wind: Double) -> Bool {
        time += dt
        var push = Vec()
        if !released, let g = grip() {
            let h = Vec(x: g.x, y: g.y)
            if !started { started = true; for i in balls.indices { balls[i].at = h + Vec(x: 0, y: 4) } }
            if dt > 0 { push = (h - hand) * (1 / dt) }
            hand = h
        } else { released = true; gone += dt; if !started { return false } }
        let lines = CGMutablePath()
        for i in balls.indices {
            var b = balls[i]
            let want = time > Double(i) * 0.22 ? 1.0 : 0
            b.fullV += ((want - b.full) * 60 - b.fullV * 10) * dt; b.full = max(0.02, b.full + b.fullV * dt)
            if released { // up and away, each on its own
                b.v = b.v + Vec(x: (sin(time * 1.3 + b.phase) * 14 + b.rest.x * 1.1 + wind * 60 - b.v.x) * 1.5 * dt, y: (75 + Double(i) * 12 - b.v.y) * 1.6 * dt)
                b.at = b.at + b.v * dt
            } else {
                let sway = Vec(x: sin(time * 1.5 + b.phase) * 2.2 + wind * 9, y: sin(time * 2.1 + b.phase) * 1.2)
                let to = hand + (Vec(x: b.rest.x, y: 6 + (b.rest.y - 6) * min(1, b.full)) + sway) * size
                b.v = (b.v + (to - b.at) * (90 * dt) + (push - b.v) * (5 * dt)) * exp(-3 * dt)
                b.at = b.at + b.v * dt
            }
            let foot = released ? b.at - Vec(x: b.v.x * 0.12 + sin(time * 4 + b.phase) * 3, y: 26 * size) : hand, d = b.at - foot
            lines.move(to: foot.cg); lines.addQuadCurve(to: b.at.cg, control: (foot + d * 0.5 + Vec(x: sin(time * 2.3 + b.phase) * 2.5, y: -1)).cg)
            b.layer.position = b.at.cg
            b.layer.setAffineTransform(CGAffineTransform(rotationAngle: released ? -b.v.x * 0.004 : -atan2(d.x, max(d.y, 1)) * 0.8).scaledBy(x: b.full, y: b.full))
            balls[i] = b
        }
        strings.path = lines
        layer.opacity = Float(released ? max(0, min(1, (2.6 - gone) / 1.2)) : min(1, time * 8))
        return gone < 2.6
    }

    private static func image(_ i: Int, _ s: Double) -> CGImage {
        if let m = images["\(i) \(s)"] { return m }
        let c = CGContext(data: nil, width: Int(box.width * s), height: Int(box.height * s), bitsPerComponent: 8, bytesPerRow: 0, space: Palette.space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.scaleBy(x: s, y: s)
        let t = colors[i], p = CGMutablePath()
        p.move(to: CGPoint(x: 16, y: 3.5)) // narrow below, full on top
        p.addCurve(to: CGPoint(x: 29.5, y: 24), control1: CGPoint(x: 20, y: 7), control2: CGPoint(x: 29.5, y: 14)); p.addCurve(to: CGPoint(x: 16, y: 38.5), control1: CGPoint(x: 29.5, y: 32.5), control2: CGPoint(x: 23.5, y: 38.5))
        p.addCurve(to: CGPoint(x: 2.5, y: 24), control1: CGPoint(x: 8.5, y: 38.5), control2: CGPoint(x: 2.5, y: 32.5)); p.addCurve(to: CGPoint(x: 16, y: 3.5), control1: CGPoint(x: 2.5, y: 14), control2: CGPoint(x: 12, y: 7))
        let knot = CGMutablePath(); knot.addLines(between: [CGPoint(x: 16, y: 4.4), CGPoint(x: 18.6, y: 0.6), CGPoint(x: 13.4, y: 0.6)]); knot.closeSubpath()
        c.addPath(knot); c.setFillColor(rgb(t.1)); c.fillPath()
        c.saveGState(); c.addPath(p); c.clip()
        c.drawRadialGradient(Palette.gradient([rgb(t.0), rgb(t.0), rgb(t.1)]), startCenter: CGPoint(x: 11.5, y: 28), startRadius: 0, endCenter: CGPoint(x: 15, y: 23), endRadius: 21, options: [.drawsAfterEndLocation])
        c.drawRadialGradient(Palette.gradient([rgb(0xFFFFFF, 0.75), rgb(0xFFFFFF, 0)]), startCenter: CGPoint(x: 10, y: 30), startRadius: 0, endCenter: CGPoint(x: 10, y: 30), endRadius: 7, options: [])
        c.restoreGState()
        c.addPath(p); c.setStrokeColor(rgb(0x3A3040, 0.35)); c.setLineWidth(0.7); c.strokePath()
        let m = c.makeImage()!; images["\(i) \(s)"] = m
        return m
    }
}
