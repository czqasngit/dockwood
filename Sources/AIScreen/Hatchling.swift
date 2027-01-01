import AppKit

/// An egg in the grass. It wobbles, cracks, and a chick climbs out, hops about for a while and finally flies off.
final class Hatchling {
    let layer = CALayer()
    /// Screen points
    private(set) var x: Double
    private var time = 0.0, chickX: Double, height = 0.0, vy = 0.0, vx = 0.0, dir = 1.0, wait = 1.0, peck = 0.0, goal: Double?, out = 0.0, outV = 0.0
    private let egg = CALayer(), top = CALayer(), bottom = CALayer(), chick = CALayer(), wing = CALayer(), shadow = CALayer()
    private static let hatch = 8.5
    private let leaves = Double.random(in: 50...85)
    /// Something to look at, in screen points
    var focus: Double { time < Self.hatch ? x : chickX }
    var isExciting: Bool { time > 5 && time < Self.hatch + 6 || height > 30 }

    init(at x: Double, scale: Double) {
        self.x = x; chickX = x
        func image(_ w: Double, _ h: Double, _ body: (CGContext) -> Void) -> CGImage {
            let c = CGContext(data: nil, width: Int(w * scale * 1.5), height: Int(h * scale * 1.5), bitsPerComponent: 8, bytesPerRow: 0, space: Palette.space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            c.scaleBy(x: scale * 1.5, y: scale * 1.5); c.setLineCap(.round); c.setLineJoin(.round); body(c)
            return c.makeImage()!
        }
        let whole = CGMutablePath()
        whole.move(to: CGPoint(x: 11, y: 1)); whole.addCurve(to: CGPoint(x: 11, y: 25), control1: CGPoint(x: 23.5, y: 1), control2: CGPoint(x: 19, y: 25)); whole.addCurve(to: CGPoint(x: 11, y: 1), control1: CGPoint(x: 3, y: 25), control2: CGPoint(x: -1.5, y: 1))
        func shell(_ c: CGContext) {
            c.saveGState(); c.addPath(whole); c.clip()
            c.drawLinearGradient(Palette.gradient([rgb(0xFFFDF4), rgb(0xEBD9BE)]), start: CGPoint(x: 6, y: 22), end: CGPoint(x: 17, y: 2), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
            for (x, y, r) in [(6.0, 8.0, 1.3), (14, 6, 1.6), (9, 15, 1), (15.5, 14, 1.2), (11, 20, 0.9), (5, 13, 0.8)] { c.setFillColor(rgb(0xB9DDA0, 0.9)); c.fillEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)) }
            c.setFillColor(rgb(0xFFFFFF, 0.7)); c.fillEllipse(in: CGRect(x: 6, y: 15, width: 3, height: 5))
            c.restoreGState()
            c.addPath(whole); c.setStrokeColor(rgb(0x9C825C, 0.8)); c.setLineWidth(0.7); c.strokePath()
        }
        let crack: [CGPoint] = [(-1, 13), (3, 15), (6, 11.5), (9, 14.5), (12, 11), (15, 14.5), (18, 11.5), (23, 14)].map { CGPoint(x: $0.0, y: $0.1) }
        func half(_ c: CGContext, _ edge: Double) { let p = CGMutablePath(); p.addLines(between: crack + [CGPoint(x: 23, y: edge), CGPoint(x: -1, y: edge)]); p.closeSubpath(); c.addPath(p); c.clip(); shell(c); c.addLines(between: crack); c.setStrokeColor(rgb(0x9C825C)); c.setLineWidth(0.9); c.strokePath() }
        for (l, i) in [(bottom, image(22, 26) { half($0, -2) }), (top, image(22, 26) { half($0, 28) }), (egg, image(22, 26) { shell($0) })] {
            l.contents = i; l.bounds = CGRect(x: 0, y: 0, width: 17, height: 20); l.anchorPoint = CGPoint(x: 0.5, y: 0)
        }
        chick.contents = image(30, 30) { c in
            func dot(_ x: Double, _ y: Double, _ rx: Double, _ ry: Double, _ k: CGColor) { c.setFillColor(k); c.fillEllipse(in: CGRect(x: x - rx, y: y - ry, width: rx * 2, height: ry * 2)) }
            for x in [12.5, 16.5] { c.move(to: CGPoint(x: x, y: 5)); c.addLine(to: CGPoint(x: x, y: 1.4)); c.addLine(to: CGPoint(x: x + 2, y: 1)); c.setStrokeColor(rgb(0xE88A2A)); c.setLineWidth(1.2); c.strokePath() }
            let p = CGMutablePath() // body, tail and head in one
            p.move(to: CGPoint(x: 3, y: 13)); p.addCurve(to: CGPoint(x: 15, y: 3.4), control1: CGPoint(x: 4, y: 6), control2: CGPoint(x: 9, y: 3.4)); p.addCurve(to: CGPoint(x: 24, y: 12), control1: CGPoint(x: 21, y: 3.4), control2: CGPoint(x: 24, y: 7))
            p.addCurve(to: CGPoint(x: 18.5, y: 26), control1: CGPoint(x: 28, y: 19), control2: CGPoint(x: 25, y: 26)); p.addCurve(to: CGPoint(x: 11, y: 17), control1: CGPoint(x: 13, y: 26), control2: CGPoint(x: 10.5, y: 21)); p.addCurve(to: CGPoint(x: 3, y: 13), control1: CGPoint(x: 8, y: 16), control2: CGPoint(x: 5, y: 16))
            c.saveGState(); c.addPath(p); c.clip(); c.drawLinearGradient(Palette.gradient([rgb(0xFFF3A0), rgb(0xF9C63C)]), start: CGPoint(x: 12, y: 25), end: CGPoint(x: 18, y: 4), options: [.drawsAfterEndLocation]); c.restoreGState()
            c.addPath(p); c.setStrokeColor(rgb(0xB67A14, 0.75)); c.setLineWidth(0.8); c.strokePath()
            c.move(to: CGPoint(x: 18, y: 25.6)); c.addQuadCurve(to: CGPoint(x: 15.5, y: 28.6), control: CGPoint(x: 18, y: 28)); c.setStrokeColor(rgb(0xE9AE2A)); c.setLineWidth(1.1); c.strokePath()
            let b = CGMutablePath(); b.move(to: CGPoint(x: 24.6, y: 20.6)); b.addLine(to: CGPoint(x: 29, y: 18.6)); b.addLine(to: CGPoint(x: 24.8, y: 17)); b.closeSubpath(); c.addPath(b); c.setFillColor(rgb(0xF08A2C)); c.fillPath()
            dot(20.8, 20.4, 1.7, 2, rgb(0x33231A)); dot(20.3, 21.1, 0.6, 0.7, rgb(0xFFFFFF)); dot(21.5, 16.6, 1.9, 1.2, rgb(0xFF8F6E, 0.55))
        }
        chick.bounds = CGRect(x: 0, y: 0, width: 21, height: 21); chick.anchorPoint = CGPoint(x: 0.5, y: 0.05)
        wing.contents = image(14, 10) { c in
            let p = CGMutablePath(); p.move(to: CGPoint(x: 12, y: 7)); p.addCurve(to: CGPoint(x: 1, y: 4), control1: CGPoint(x: 9, y: 10), control2: CGPoint(x: 3, y: 9)); p.addCurve(to: CGPoint(x: 12, y: 7), control1: CGPoint(x: 5, y: 0), control2: CGPoint(x: 12, y: 1))
            c.addPath(p); c.setFillColor(rgb(0xFFDD66)); c.fillPath(); c.addPath(p); c.setStrokeColor(rgb(0xB67A14, 0.7)); c.setLineWidth(0.7); c.strokePath()
        }
        wing.bounds = CGRect(x: 0, y: 0, width: 9.8, height: 7); wing.anchorPoint = CGPoint(x: 0.86, y: 0.7); wing.position = CGPoint(x: 12, y: 9.5)
        chick.addSublayer(wing)
        for l in [bottom, chick, top, egg] { layer.addSublayer(l) }
        for l in [bottom, top, chick] { l.isHidden = true }
        layer.zPosition = 9 // stands in the grass
    }

    /// Returns false once it is gone. `hurry`: spring is over.
    func update(_ dt: Double, ground g: Ground, floor: (Double) -> Double, hurry: Bool) -> Bool {
        time += dt
        if hurry, time < Self.hatch { layer.opacity -= Float(dt); return layer.opacity > 0 }
        let y = floor(x) - 1
        if time < Self.hatch {
            let pop = 1 - exp(-7 * time) * cos(time * 11), near = max(0, (time - 4) / 4.5)
            let wobble = pow(max(0, sin(time * 1.9)), 6) * sin(time * 26) * (0.08 + 0.2 * near)
            egg.position = CGPoint(x: x, y: y); egg.setAffineTransform(CGAffineTransform(rotationAngle: wobble).scaledBy(x: pop, y: pop))
            if time > 6.8, bottom.isHidden { egg.isHidden = true; bottom.isHidden = false; top.isHidden = false } // cracked
            for l in [bottom, top] { l.position = CGPoint(x: x, y: y); l.setAffineTransform(CGAffineTransform(rotationAngle: wobble)) }
            return true
        }
        let t = time - Self.hatch
        // The lid flies off, the shell stays for a while
        let fly = min(1, t / 0.7)
        top.position = CGPoint(x: x - 20 * fly, y: y + 26 * sin(fly * .pi) - 8 * fly); top.setAffineTransform(CGAffineTransform(rotationAngle: 2.6 * fly))
        for l in [top, bottom] { l.opacity = Float(max(0, min(1, 9 - t))) }
        chick.isHidden = false
        outV += ((1 - out) * 90 - outV * 9) * dt; out += outV * dt
        let leaving = t > leaves || hurry
        if leaving { // off into the wide world
            if vy == 0 { vy = 30; dir = chickX > (g.minX + g.maxX) / 2 ? -1 : 1 }
            vy += 26 * dt; height += vy * dt; vx = mix(vx, dir * 95, 1 - exp(-1.5 * dt)); chickX += vx * dt
            layer.zPosition = 16
            if height > 700 { return false }
            layer.opacity = Float(min(1, max(0, (620 - height) / 200)))
        } else {
            wait -= dt; peck = max(0, peck - dt)
            if height <= 0, wait < 0 {
                if goal == nil { goal = min(max(chickX + .random(in: -110...110), g.minX + 40), g.maxX - 40) }
                if abs(goal! - chickX) < 9 { goal = nil; if Bool.random() { peck = 0.9 }; wait = .random(in: 1...3.5) } else { dir = goal! > chickX ? 1 : -1; vy = 62; height = 0.1; vx = dir * 46; wait = 0.12 }
            }
            if height > 0 { vy -= 420 * dt; height += vy * dt; chickX += vx * dt; if height <= 0 { height = 0; vy = 0 } }
        }
        let squash = height <= 0 && wait < 0.1 && goal != nil ? 0.9 : 1, nod = peck > 0 ? -max(0, sin(peck * 14)) * 0.7 : 0
        chick.position = CGPoint(x: chickX, y: floor(chickX) - 1 + height + (t < 0.6 ? 6 * (1 - t / 0.6) : 0))
        chick.setAffineTransform(CGAffineTransform(scaleX: dir * out, y: out * squash).rotated(by: nod + (leaving ? 0.25 : 0)))
        wing.setAffineTransform(CGAffineTransform(rotationAngle: height > 0 ? sin(time * 38) * 0.9 : 0.05 * sin(time * 3)))
        return true
    }
}
