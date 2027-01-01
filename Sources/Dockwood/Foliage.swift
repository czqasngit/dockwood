import CoreGraphics
import SpriteKit

/// Autumn leaves and cherry petals
enum Foliage {
    typealias Tint = (UInt32, UInt32)
    private static let autumn: [Tint] = [(0xF2A33A, 0xD9652B), (0xE4572E, 0xA82A22), (0xF6C945, 0xD9912A), (0xB98A3C, 0x7E5426)]
    private static let spring: [Tint] = [(0xFFE3EC, 0xFFB3CB), (0xFFD3E1, 0xF893B4), (0xFFF1F5, 0xFFC6D8)]

    /// Plain images are kept as well: reading them back from a texture takes the GPU about 100 ms
    static let leafImages: [CGImage] = {
        var out: [CGImage] = []
        for (i, t) in autumn.enumerated() {
            out.append(make { maple($0, t.0, t.1) })
            out.append(make { c in if i % 2 == 0 { ginkgo(c, t.0, t.1) } else { oval(c, t.0, t.1) } })
        }
        return out
    }()
    static let petalImages: [CGImage] = spring.map { t in make { petal($0, t.0, t.1) } }
    static let leaves = leafImages.map(texture), petals = petalImages.map(texture)

    static let seeds: [SKTexture] = [texture(make { c in c.scaleBy(x: 2, y: 2); Meadow.Art.seed(c) })]

    private static func make(_ draw: (CGContext) -> Void) -> CGImage {
        let c = CGContext(data: nil, width: 96, height: 96, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.scaleBy(x: 2, y: 2); c.translateBy(x: 24, y: 24); c.setLineCap(.round); c.setLineJoin(.round); draw(c)
        return c.makeImage()!
    }
    private static func texture(_ i: CGImage) -> SKTexture { let t = SKTexture(cgImage: i); t.usesMipmaps = true; return t }

    private static func color(_ h: UInt32, _ a: Double = 1) -> CGColor { CGColor(srgbRed: Double(h >> 16 & 255) / 255, green: Double(h >> 8 & 255) / 255, blue: Double(h & 255) / 255, alpha: a) }

    private static func paint(_ c: CGContext, _ p: CGPath, _ a: UInt32, _ b: UInt32) {
        c.saveGState()
        c.addPath(p); c.clip()
        c.drawLinearGradient(CGGradient(colorsSpace: nil, colors: [color(a), color(b)] as CFArray, locations: nil)!, start: CGPoint(x: -8, y: 18), end: CGPoint(x: 8, y: -18), options: [.drawsAfterEndLocation, .drawsBeforeStartLocation])
        c.restoreGState()
        c.addPath(p); c.setStrokeColor(color(b, 0.8)); c.setLineWidth(1); c.strokePath()
    }

    private static func veins(_ c: CGContext, _ lines: [(CGPoint, CGPoint)], _ col: CGColor) {
        for l in lines { c.move(to: l.0); c.addLine(to: l.1) }
        c.setStrokeColor(col); c.setLineWidth(1); c.strokePath()
    }

    private static func maple(_ c: CGContext, _ a: UInt32, _ b: UInt32) {
        let half: [(Double, Double)] = [(0, 20), (3.6, 12), (7, 14), (6.4, 6.5), (13, 10), (14, 7), (19, 5.5), (14.5, 0), (16, -3), (8, -7), (9, -10.5), (1.2, -9)]
        let p = CGMutablePath()
        p.move(to: CGPoint(x: 0, y: 20))
        for q in half.dropFirst() { p.addLine(to: CGPoint(x: q.0, y: q.1)) }
        for q in half.dropFirst().reversed() { p.addLine(to: CGPoint(x: -q.0, y: q.1)) }
        p.closeSubpath()
        veins(c, [(CGPoint(x: 0, y: -8), CGPoint(x: 1.5, y: -20))], color(b))
        paint(c, p, a, b)
        let o = CGPoint(x: 0, y: -7)
        veins(c, [(o, CGPoint(x: 0, y: 15)), (o, CGPoint(x: 13, y: 4)), (o, CGPoint(x: -13, y: 4))], color(0xFFF0C0, 0.45))
    }

    private static func oval(_ c: CGContext, _ a: UInt32, _ b: UInt32) {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: 0, y: 20)); p.addQuadCurve(to: CGPoint(x: 0, y: -14), control: CGPoint(x: 17, y: 2)); p.addQuadCurve(to: CGPoint(x: 0, y: 20), control: CGPoint(x: -17, y: 2))
        veins(c, [(CGPoint(x: 0, y: -13), CGPoint(x: -1, y: -21))], color(b))
        paint(c, p, a, b)
        var lines = [(CGPoint(x: 0, y: -13), CGPoint(x: 0, y: 16))]
        for y in [-6.0, 0, 6] { for s in [-1.0, 1.0] { lines.append((CGPoint(x: 0, y: y), CGPoint(x: 5.5 * s, y: y + 5))) } }
        veins(c, lines, color(0xFFF0C0, 0.45))
    }

    private static func ginkgo(_ c: CGContext, _ a: UInt32, _ b: UInt32) {
        let p = CGMutablePath(), o = CGPoint(x: 0, y: -10)
        p.move(to: o); p.addQuadCurve(to: CGPoint(x: 19, y: 7), control: CGPoint(x: 8, y: -6)); p.addQuadCurve(to: CGPoint(x: 1.5, y: 15), control: CGPoint(x: 14, y: 18))
        p.addLine(to: CGPoint(x: 0, y: 8)); p.addLine(to: CGPoint(x: -1.5, y: 15)); p.addQuadCurve(to: CGPoint(x: -19, y: 7), control: CGPoint(x: -14, y: 18)); p.addQuadCurve(to: o, control: CGPoint(x: -8, y: -6))
        veins(c, [(o, CGPoint(x: 2, y: -21))], color(b))
        paint(c, p, a, b)
        veins(c, [-13.0, -7, 7, 13].map { (o, CGPoint(x: $0, y: 11 - abs($0) * 0.25)) }, color(0xFFF6D0, 0.4))
    }

    private static func petal(_ c: CGContext, _ a: UInt32, _ b: UInt32) {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: 0, y: -19)); p.addCurve(to: CGPoint(x: 5, y: 19), control1: CGPoint(x: 14, y: -9), control2: CGPoint(x: 17, y: 12)); p.addLine(to: CGPoint(x: 0, y: 13.5))
        p.addLine(to: CGPoint(x: -5, y: 19)); p.addCurve(to: CGPoint(x: 0, y: -19), control1: CGPoint(x: -17, y: 12), control2: CGPoint(x: -14, y: -9))
        paint(c, p, a, b)
        veins(c, [-4.0, 0, 4].map { (CGPoint(x: 0, y: -15), CGPoint(x: $0, y: 6)) }, color(b, 0.45))
    }
}
