import CoreGraphics
import Foundation

/// Procedural six-armed ice crystals, each style with its own branches
enum Snowflake {
    static let styles = 6

    static func draw(_ style: Int, in c: CGContext, size: Double) {
        let r = size * 0.44
        c.saveGState()
        c.translateBy(x: size / 2, y: size / 2)
        c.setLineCap(.round); c.setLineJoin(.round)
        let p = CGMutablePath()
        for k in 0..<6 { arm(style, r, CGAffineTransform(rotationAngle: Double(k) * .pi / 3), p) }
        // A blue-grey outline first so it shows on light backgrounds, then the white crystal
        for (w, col) in [(0.105, CGColor(srgbRed: 0.42, green: 0.58, blue: 0.8, alpha: 0.42)),
                         (0.058, CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))] {
            c.addPath(p); c.setStrokeColor(col); c.setLineWidth(size * w); c.strokePath()
        }
        c.restoreGState()
    }

    private static func arm(_ style: Int, _ r: Double, _ t: CGAffineTransform, _ p: CGMutablePath) {
        func line(_ a: CGPoint, _ b: CGPoint) { p.move(to: a, transform: t); p.addLine(to: b, transform: t) }
        func branch(_ at: Double, _ len: Double) {
            for s in [-1.0, 1.0] {
                line(CGPoint(x: r * at, y: 0), CGPoint(x: r * (at + len * 0.5), y: s * r * len * 0.866))
            }
        }
        line(.zero, CGPoint(x: r, y: 0))
        switch style {
        case 0: branch(0.55, 0.34)
        case 1: branch(0.36, 0.3); branch(0.66, 0.26)
        case 2: branch(0.62, 0.38); hexagon(0.3)
        case 3: branch(0.42, 0.42); branch(0.74, 0.2)
        case 4: branch(0.74, 0.26); hexagon(0.42)
        default: branch(0.3, 0.24); branch(0.54, 0.32); branch(0.78, 0.18)
        }
        func hexagon(_ k: Double) { line(CGPoint(x: r * k, y: 0), CGPoint(x: r * k / 2, y: r * k * 0.866)) }
    }
}
