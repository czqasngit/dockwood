import AppKit

/// Carries whoever lost the window under their feet down to the Dock, then sinks to the ground beside them
final class Parachute {
    /// Where the lines are held (screen points) and how far the wearer leans; nil before it opens and once they have landed
    typealias Grip = (x: Double, y: Double, lean: Double)
    let layer = CALayer()
    private let grip: () -> Grip?
    private let size: Double
    private var open = 0.0, openV = 0.0, tilt = 0.0, tiltV = 0.0, time = 0.0, folded = 0.0
    private var x = 0.0, y = 0.0, vx = 0.0, out = false

    private static let box = CGSize(width: 124, height: 104)
    private static let colors: [(UInt32, UInt32)] = [(0xE8604C, 0xFFF4E2), (0x3F8FD2, 0xF4FAFF), (0xF2A93B, 0xFFF8E4), (0x57A773, 0xF3FBEF), (0x8E6CC9, 0xF8F2FF), (0xE57FA3, 0xFFF3F6)]

    /// `spread`: half the distance between the two grips
    init(size: Double, spread: Double, color: Int, scale: Double, grip: @escaping () -> Grip?) {
        self.size = size; self.grip = grip
        let b = Self.box, s = scale * size
        let c = CGContext(data: nil, width: Int(b.width * s), height: Int(b.height * s), bitsPerComponent: 8, bytesPerRow: 0, space: Palette.space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.scaleBy(x: s, y: s)
        Self.draw(c, Self.colors[color % Self.colors.count], spread)
        layer.contents = c.makeImage()
        layer.bounds = CGRect(x: 0, y: 0, width: b.width * size, height: b.height * size)
        layer.anchorPoint = CGPoint(x: 0.5, y: 0)
        layer.zPosition = 15.5 // behind the falling character
        layer.opacity = 0
    }

    /// Returns false once it is gone
    func update(_ dt: Double) -> Bool {
        time += dt
        if folded == 0, let g = grip() {
            if !out { out = true; time = 0; x = g.x }
            if dt > 0 { vx = mix(vx, (g.x - x) / dt, 0.2) }
            x = g.x; y = g.y
            // Bursts open, overshoots a little, then breathes with the air
            openV += ((1 - open) * 130 - openV * 13) * dt; open += openV * dt
            tiltV += ((g.lean - tilt) * 60 - tiltV * 9) * dt; tilt += tiltV * dt
            let breath = sin(time * 5.2) * 0.018, o = max(0.02, open)
            set(tilt, 0.12 + 0.88 * o + breath, min(1.12, 0.45 + 0.55 * o) - breath)
            layer.opacity = Float(min(1, time * 9))
            return true
        }
        if !out { return time < 1 } // still packed
        // Nobody hangs on it any more: the canopy drifts on, collapses and fades
        folded += dt
        let f = min(1, folded / 1.3), soft = f * f * (3 - 2 * f)
        x += max(-60, min(60, vx == 0 ? 20 : vx)) * (1 - f) * dt + (tilt < 0 ? -14 : 14) * dt
        y -= 26 * size * dt
        set(tilt + (tilt < 0 ? -0.5 : 0.5) * soft, 1 + 0.1 * sin(f * .pi) - 0.12 * soft, 1 - 0.8 * soft)
        layer.opacity = Float(min(1, (1 - f) * 2.2))
        return f < 1
    }

    private func set(_ angle: Double, _ sx: Double, _ sy: Double) {
        layer.position = CGPoint(x: x, y: y)
        layer.setAffineTransform(CGAffineTransform(rotationAngle: -angle).scaledBy(x: sx, y: sy))
    }

    /// A striped dome with a scalloped hem; its lines run together into two grips
    private static func draw(_ c: CGContext, _ colors: (UInt32, UInt32), _ spread: Double) {
        c.setLineCap(.round); c.setLineJoin(.round)
        let mid = box.width / 2, top = 101.0, hem = 62.0, half = 56.0, n = 7
        func rim(_ i: Int) -> CGPoint { // seen slightly from below, so the gores get narrower towards the sides
            let a = Double(i) / Double(n) * .pi
            return CGPoint(x: mid - cos(a) * half, y: hem - sin(a) * 4)
        }
        for i in 0...n {
            let p = rim(i)
            c.move(to: p); c.addLine(to: CGPoint(x: mid + (Double(i) < Double(n) / 2 ? -spread : spread), y: 1))
        }
        c.setStrokeColor(rgb(0x6A6258, 0.75)); c.setLineWidth(0.8); c.strokePath()
        func seam(_ i: Int) -> CGPoint { // control point that makes a seam bulge like a dome
            let p = rim(i)
            return CGPoint(x: mid + (p.x - mid) * 0.94, y: top - 3)
        }
        let crown = CGPoint(x: mid, y: top), whole = CGMutablePath()
        for i in 0..<n {
            let a = rim(i), b = rim(i + 1), g = CGMutablePath()
            g.move(to: crown)
            g.addQuadCurve(to: a, control: seam(i))
            g.addQuadCurve(to: b, control: CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2 + 7))
            g.addQuadCurve(to: crown, control: seam(i + 1))
            g.closeSubpath()
            c.addPath(g); c.setFillColor(rgb(i % 2 == 0 ? colors.0 : colors.1)); c.fillPath()
            whole.addPath(g)
        }
        // Light from the upper left, shade towards the lower right
        c.saveGState(); c.addPath(whole); c.clip()
        c.drawRadialGradient(Palette.gradient([rgb(0xFFFFFF, 0.5), rgb(0xFFFFFF, 0)]), startCenter: CGPoint(x: mid - 22, y: 90), startRadius: 0, endCenter: CGPoint(x: mid - 22, y: 90), endRadius: 38, options: [])
        c.drawLinearGradient(Palette.gradient([rgb(0x1B2440, 0), rgb(0x1B2440, 0.26)]), start: CGPoint(x: mid, y: 84), end: CGPoint(x: mid + 26, y: 54), options: [.drawsAfterEndLocation])
        c.restoreGState()
        c.addPath(whole); c.setStrokeColor(rgb(0x3A3040, 0.4)); c.setLineWidth(0.8); c.strokePath()
    }
}
