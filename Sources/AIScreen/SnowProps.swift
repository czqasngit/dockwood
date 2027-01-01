import AppKit

/// Renders a small piece of vector content to an image (elf units, origin at the bottom centre)
final class Canvas {
    let layer = CALayer()
    private let ctx: CGContext, size: CGSize, k: Double

    init(_ size: CGSize, scale: Double) {
        self.size = size
        k = Elf.scale * scale
        ctx = CGContext(data: nil, width: Int(size.width * k), height: Int(size.height * k), bitsPerComponent: 8, bytesPerRow: 0,
                        space: Palette.space, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
        layer.bounds = CGRect(x: 0, y: 0, width: size.width * Elf.scale, height: size.height * Elf.scale)
        layer.anchorPoint = CGPoint(x: 0.5, y: 0)
    }

    func draw(_ body: (CGContext) -> Void) {
        ctx.clear(CGRect(x: 0, y: 0, width: ctx.width, height: ctx.height))
        ctx.saveGState()
        ctx.scaleBy(x: k, y: k)
        ctx.translateBy(x: size.width / 2, y: 0)
        ctx.setLineCap(.round)
        body(ctx)
        ctx.restoreGState()
        layer.contents = ctx.makeImage()
    }
}

/// Snowball: slightly irregular outline, fixed lighting, dimples that turn as it rolls
func drawSnowball(_ c: CGContext, at p: CGPoint, radius r: Double, roll: Double) {
    guard r > 0.5 else { return }
    let path = CGMutablePath()
    for i in 0...28 {
        let a = Double(i) / 28 * 2 * .pi, q = r * (1 + 0.022 * sin(a * 3 - roll * 3) + 0.016 * sin(a * 7 - roll * 7 + 1))
        let pt = CGPoint(x: p.x + cos(a) * q, y: p.y + sin(a) * q)
        if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
    }
    path.closeSubpath()
    c.saveGState()
    c.addPath(path); c.clip()
    c.drawRadialGradient(Palette.gradient([rgb(0xFFFFFF), rgb(0xF3F8FF), rgb(0xB4CAE6)]), startCenter: CGPoint(x: p.x - r * 0.3, y: p.y + r * 0.38), startRadius: 0,
                         endCenter: CGPoint(x: p.x, y: p.y), endRadius: r * 1.25, options: [.drawsAfterEndLocation])
    for i in 0..<5 {
        let a = Double(i) * 1.31 - roll, d = r * (0.35 + 0.11 * Double(i % 4)), w = r * 0.15
        c.setFillColor(rgb(0x9DB9DC, 0.32))
        c.fillEllipse(in: CGRect(x: p.x + cos(a) * d - w, y: p.y + sin(a) * d - w * 0.6, width: w * 2, height: w * 1.2))
    }
    c.restoreGState()
    c.addPath(path); c.setStrokeColor(rgb(0x7F9CC4, 0.5)); c.setLineWidth(0.7); c.strokePath()
}

final class Snowman {
    static let grow = 1.3
    private static let base = [13.0, 9.6, 7.2], baseY = [12.0, 31.0, 45.5]
    static let radii = base.map { $0 * grow }
    let canvas: Canvas
    let x: Double
    var balls = 0
    /// How far the hat, face, stick arms and scarf have popped in
    var parts = [0.0, 0.0, 0.0, 0.0]
    var melt = 0.0
    var life = 150.0
    private var drawn = ""

    init(x: Double, scale: Double) { self.x = x; canvas = Canvas(CGSize(width: 110, height: 112), scale: scale) }

    static func center(_ i: Int) -> Double { baseY[i] * grow }

    func render() {
        let key = "\(balls) \(parts.map { Int($0 * 30) }) \(Int(melt * 200))"
        guard key != drawn else { return }
        drawn = key
        canvas.draw { c in
            let sy = 1 - melt * 0.85, sx = 1 + melt * 0.35
            c.setAlpha(melt > 0.8 ? (1 - melt) * 5 : 1)
            c.beginTransparencyLayer(auxiliaryInfo: nil)
            c.scaleBy(x: sx * Self.grow, y: max(sy, 0.05) * Self.grow)
            func pop(_ i: Int, _ at: CGPoint, _ body: () -> Void) {
                let t = parts[i]
                guard t > 0 else { return }
                let s = 1 + sin(min(t, 1) * .pi) * 0.35 - (1 - min(t, 1)) // pop in
                c.saveGState()
                c.translateBy(x: at.x, y: at.y); c.scaleBy(x: s, y: s); body(); c.restoreGState()
            }
            func line(_ pts: [(Double, Double)], _ col: CGColor, _ w: Double) {
                c.move(to: CGPoint(x: pts[0].0, y: pts[0].1)); for p in pts.dropFirst() { c.addLine(to: CGPoint(x: p.0, y: p.1)) }
                c.setStrokeColor(col); c.setLineWidth(w); c.strokePath()
            }
            for s in [-1.0, 1.0] {
                pop(2, CGPoint(x: s * 8.5, y: 33)) {
                    line([(0, 0), (s * 13, 8)], rgb(0x6A4633), 1.7); line([(s * 9, 5.6), (s * 10, 11)], rgb(0x6A4633), 1.2); line([(s * 10, 6.2), (s * 15, 5)], rgb(0x6A4633), 1.1)
                }
            }
            for i in 0..<balls { drawSnowball(c, at: CGPoint(x: 0, y: Self.baseY[i]), radius: Self.base[i], roll: Double(i) * 1.7) }
            func dot(_ x: Double, _ y: Double, _ r: Double, _ col: CGColor) { c.setFillColor(col); c.fillEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)) }
            pop(1, CGPoint(x: 0, y: 46)) {
                for s in [-1.0, 1.0] { dot(s * 2.7, 1.8, 1.05, rgb(0x2A2530)); dot(s * 2.7 - 0.3, 2.2, 0.35, rgb(0xFFFFFF)); dot(s * 4.4, -1.6, 1.3, rgb(0xFF9C94, 0.5)) }
                c.move(to: CGPoint(x: -0.6, y: 0.9)); c.addLine(to: CGPoint(x: 7, y: -0.9)); c.addLine(to: CGPoint(x: -0.6, y: -1.3)); c.closePath()
                c.setFillColor(rgb(0xF58A33)); c.fillPath()
                c.move(to: CGPoint(x: -2.2, y: -3)); c.addQuadCurve(to: CGPoint(x: 2.4, y: -3), control: CGPoint(x: 0.1, y: -5)); c.setStrokeColor(rgb(0x4A3A40)); c.setLineWidth(0.8); c.strokePath()
                dot(0, -13, 1.1, rgb(0x3A3440)); dot(0, -18, 1.1, rgb(0x3A3440))
            }
            pop(3, CGPoint(x: 0, y: 39)) {
                c.move(to: CGPoint(x: -7, y: 1)); c.addQuadCurve(to: CGPoint(x: 7, y: 1), control: CGPoint(x: 0, y: -2.6))
                c.setStrokeColor(rgb(0xD9485A)); c.setLineWidth(3.6); c.strokePath()
                line([(4.5, -0.6), (6, -9)], rgb(0xE9596A), 3.4)
            }
            pop(0, CGPoint(x: 0, y: 50.5)) {
                c.rotate(by: -0.1)
                c.setFillColor(rgb(0x3A3F5C)); c.addPath(CGPath(roundedRect: CGRect(x: -5.2, y: 0, width: 10.4, height: 10.5), cornerWidth: 1.6, cornerHeight: 1.6, transform: nil)); c.fillPath()
                c.setFillColor(rgb(0xE9596A)); c.fill(CGRect(x: -5.2, y: 1.6, width: 10.4, height: 2.4))
                c.setFillColor(rgb(0x2C3049)); c.addPath(CGPath(roundedRect: CGRect(x: -8.6, y: -1, width: 17.2, height: 2.4), cornerWidth: 1.2, cornerHeight: 1.2, transform: nil)); c.fillPath()
            }
            c.endTransparencyLayer()
        }
    }
}

/// 16×16 heart and star
func drawHeart(_ c: CGContext) {
    let p = CGMutablePath()
    p.move(to: CGPoint(x: 8, y: 2))
    p.addCurve(to: CGPoint(x: 8, y: 11.5), control1: CGPoint(x: -3.5, y: 9), control2: CGPoint(x: 4, y: 17.5))
    p.addCurve(to: CGPoint(x: 8, y: 2), control1: CGPoint(x: 12, y: 17.5), control2: CGPoint(x: 19.5, y: 9))
    drawBadge(c, p, [rgb(0xFF9DB0), rgb(0xEE4F72)])
}

func drawStar(_ c: CGContext) {
    let p = CGMutablePath()
    for i in 0..<10 {
        let a = Double(i) * .pi / 5 + .pi / 2, r = i % 2 == 0 ? 6.6 : 3.1
        let q = CGPoint(x: 8 + cos(a) * r, y: 7.6 + sin(a) * r)
        if i == 0 { p.move(to: q) } else { p.addLine(to: q) }
    }
    p.closeSubpath()
    drawBadge(c, p, [rgb(0xFFEFA0), rgb(0xF7B62E)])
}

private func drawBadge(_ c: CGContext, _ p: CGPath, _ colors: [CGColor]) {
    c.setLineJoin(.round)
    c.addPath(p); c.setStrokeColor(rgb(0xFFFFFF)); c.setLineWidth(2); c.strokePath()
    c.saveGState()
    c.addPath(p); c.clip()
    c.drawLinearGradient(Palette.gradient(colors), start: CGPoint(x: 5, y: 14), end: CGPoint(x: 9, y: 2), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    c.restoreGState()
}

/// Small 58×32 rain cloud
func drawCloud(_ c: CGContext) {
    let p = CGMutablePath()
    for (x, y, r) in [(15.0, 13.0, 10.0), (28, 18, 12.5), (42, 14, 10.5)] { p.addEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)) }
    p.addRoundedRect(in: CGRect(x: 6, y: 3, width: 46, height: 14), cornerWidth: 7, cornerHeight: 7)
    let shape = p.normalized(using: .winding)
    c.saveGState()
    c.addPath(shape); c.clip()
    c.drawLinearGradient(Palette.gradient([rgb(0xB7C0D3), rgb(0x76819C)]), start: CGPoint(x: 26, y: 30), end: CGPoint(x: 32, y: 3), options: [])
    c.restoreGState()
    c.addPath(shape); c.setStrokeColor(rgb(0x55607C, 0.6)); c.setLineWidth(0.8); c.strokePath()
}

/// A little cloud of breath
func drawPuff(_ c: CGContext) {
    for (x, y, r, a) in [(6.0, 7.0, 4.6, 0.55), (10.5, 8.6, 4.2, 0.5), (8, 10.6, 3.6, 0.5)] {
        c.drawRadialGradient(Palette.gradient([rgb(0xFFFFFF, a + 0.25), rgb(0xF2F7FF, a), rgb(0xF2F7FF, 0)]), startCenter: CGPoint(x: x, y: y), startRadius: 0, endCenter: CGPoint(x: x, y: y), endRadius: r + 1, options: [])
    }
}

func drawSweat(_ c: CGContext) {
    let p = CGMutablePath()
    p.move(to: CGPoint(x: 8, y: 14)); p.addCurve(to: CGPoint(x: 8, y: 3), control1: CGPoint(x: 9, y: 10), control2: CGPoint(x: 15, y: 3)); p.addCurve(to: CGPoint(x: 8, y: 14), control1: CGPoint(x: 1, y: 3), control2: CGPoint(x: 7, y: 10))
    drawBadge(c, p, [rgb(0xD8F2FF), rgb(0x5FB4EA)])
}
