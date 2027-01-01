import SpriteKit

/// Fireworks and large banners, drawn in the same full-screen scene as the rain and snow
final class Fireworks {
    private struct Spark { let node: SKSpriteNode; var vx = 0.0, vy = 0.0, life = 0.0, full = 1.0, drag = 0.0, fall = 0.0, twinkle = 0.0, size = 4.0 }
    private struct Rocket { var x: Double, y: Double, vx: Double, vy: Double, top: Double, color: Int, trail = 0.0 }

    private unowned let scene: SKScene
    private let texture: SKTexture
    private var sparks: [Spark] = [], next = 0
    private var rockets: [Rocket] = []
    private var remaining = 0.0, wait = 0.0, gap = 0.5
    private var range = 0.0...1.0, base = 0.0
    /// Overall intensity, follows the rain and snow density
    var strength = 0.4
    private var tail = 0.0
    var isActive: Bool { remaining > 0 || tail > 0 || !banners.isEmpty }
    var onFlash: ((Double, NSColor) -> Void)?

    static let colors: [NSColor] = [(1, 0.42, 0.42), (1, 0.8, 0.36), (0.45, 0.85, 1), (0.66, 1, 0.6), (1, 0.58, 0.88), (0.76, 0.66, 1), (1, 0.95, 0.82)]
        .map { NSColor(srgbRed: $0.0, green: $0.1, blue: $0.2, alpha: 1) }

    init(scene: SKScene, texture: SKTexture) { self.scene = scene; self.texture = texture }

    private struct Banner { let node: SKSpriteNode; var age = 0.0; let hold: Double }
    private var banners: [Banner] = []

    /// Keep launching from above the Dock
    func show(seconds: Double, gap: Double, from range: ClosedRange<Double>, base: Double) {
        remaining = seconds; self.gap = gap; self.range = range; self.base = base; wait = 0
        guard sparks.isEmpty else { return }
        for _ in 0..<1100 {
            let n = SKSpriteNode(texture: texture, size: CGSize(width: 4, height: 4))
            n.isHidden = true; n.colorBlendFactor = 1; n.zPosition = 20
            scene.addChild(n)
            sparks.append(Spark(node: n))
        }
    }

    private func emit(_ x: Double, _ y: Double, _ vx: Double, _ vy: Double, life: Double, size: Double, color: NSColor, drag: Double, fall: Double) {
        let size = size * 1.5
        let i = next
        next = (next + 1) % sparks.count
        sparks[i].vx = vx; sparks[i].vy = vy; sparks[i].life = life; sparks[i].full = life
        sparks[i].drag = drag; sparks[i].fall = fall; sparks[i].twinkle = .random(in: 0...6)
        let n = sparks[i].node
        n.position = CGPoint(x: x, y: y); n.size = CGSize(width: size, height: size); n.zRotation = 0; sparks[i].size = size; n.color = color; n.isHidden = false; n.alpha = 0
    }

    private func burst(_ r: Rocket) {
        let color = Self.colors[r.color], second = Self.colors[(r.color + 2) % Self.colors.count], kind = Int.random(in: 0...4)
        onFlash?(r.x, color)
        switch kind {
        case 0: // ring with a filled centre
            for i in 0..<40 { let a = Double(i) / 40 * 2 * .pi; emit(r.x, r.y, cos(a) * 330, sin(a) * 330, life: 1.5, size: 6, color: color, drag: 1.7, fall: 45) }
            for _ in 0..<14 { let a = Double.random(in: 0...(2 * .pi)), v = Double.random(in: 30...150); emit(r.x, r.y, cos(a) * v, sin(a) * v, life: 1.3, size: 5, color: second, drag: 1.6, fall: 45) }
        case 1: // willow
            for _ in 0..<54 { let a = Double.random(in: 0...(2 * .pi)), v = 270 * Double.random(in: 0.2...1).squareRoot(); emit(r.x, r.y, cos(a) * v, sin(a) * v + 30, life: .random(in: 1.9...2.7), size: 4.5, color: Self.colors[1], drag: 1.5, fall: 85) }
        case 2: // heart
            for i in 0..<42 {
                let t = Double(i) / 42 * 2 * .pi, hx = 16 * pow(sin(t), 3), hy = 13 * cos(t) - 5 * cos(2 * t) - 2 * cos(3 * t) - cos(4 * t)
                emit(r.x, r.y, hx * 17, hy * 17, life: 1.7, size: 6, color: Self.colors[4], drag: 1.7, fall: 32)
            }
        default: // peony
            for i in 0..<66 { let a = Double.random(in: 0...(2 * .pi)), v = 340 * Double.random(in: 0.05...1).squareRoot(); emit(r.x, r.y, cos(a) * v, sin(a) * v, life: .random(in: 1.2...1.9), size: .random(in: 4...7), color: i % 3 == 0 ? second : color, drag: 1.7, fall: 50) }
        }
        emit(r.x, r.y, 0, 0, life: 0.3, size: 56, color: color, drag: 0, fall: 0)
    }

    func update(_ dt: Double) {
        updateBanners(dt)
        tail = remaining > 0 ? 5 : max(0, tail - dt)
        if remaining > 0 {
            remaining -= dt; wait -= dt
            if wait <= 0 {
                wait = gap * .random(in: 0.5...1.5)
                let h = Double(scene.size.height), top = h * .random(in: 0.5...0.86), g = 260.0
                rockets.append(Rocket(x: .random(in: range), y: base, vx: .random(in: -35...35), vy: (2 * g * (top - base)).squareRoot(), top: top, color: .random(in: 0..<Self.colors.count)))
            }
        }
        for i in rockets.indices {
            rockets[i].vy -= 260 * dt; rockets[i].x += rockets[i].vx * dt; rockets[i].y += rockets[i].vy * dt
            rockets[i].trail += dt
            if rockets[i].trail > 0.022 {
                rockets[i].trail = 0
                emit(rockets[i].x, rockets[i].y, .random(in: -9...9), -30, life: 0.45, size: 4, color: Self.colors[1], drag: 1, fall: 30)
            }
        }
        rockets.removeAll { r in if r.vy < 45 { burst(r); return true }; return false }
        for i in sparks.indices where sparks[i].life > 0 {
            sparks[i].life -= dt
            let k = exp(-sparks[i].drag * dt)
            sparks[i].vx *= k; sparks[i].vy = sparks[i].vy * k - sparks[i].fall * dt
            let n = sparks[i].node, left = max(0, sparks[i].life / sparks[i].full)
            n.position.x += sparks[i].vx * dt; n.position.y += sparks[i].vy * dt
            // Stretch into streaks at speed, shrink back to dots when slow
            let v = hypot(sparks[i].vx, sparks[i].vy)
            if sparks[i].size < 60 {
                n.size = CGSize(width: sparks[i].size * (0.55 + 0.45 * left), height: sparks[i].size + min(46, v * 0.13))
                n.zRotation = atan2(sparks[i].vy, sparks[i].vx) - .pi / 2
            }
            n.alpha = min(1, left * 1.8) * strength * (sparks[i].size > 60 ? 0.45 : 1) * (left < 0.45 ? 0.7 + 0.3 * sin(sparks[i].life * 34 + sparks[i].twinkle) : 1)
            if sparks[i].life <= 0 { n.isHidden = true }
        }
    }

    // MARK: Banner

    /// Pop up a line of large text, hold it for a few seconds, then fade out
    func banner(_ text: String, size: Double, y: Double, hold: Double) {
        let base = NSFont.systemFont(ofSize: size, weight: .heavy)
        let font = base.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: size) } ?? base
        let fill = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: NSColor(srgbRed: 1, green: 0.95, blue: 0.8, alpha: 1)])
        let edge = NSAttributedString(string: text, attributes: [.font: font, .strokeWidth: 9, .strokeColor: NSColor(srgbRed: 0.75, green: 0.2, blue: 0.27, alpha: 0.95)])
        let s = fill.size(), pad = size * 0.16
        let img = NSImage(size: NSSize(width: s.width + pad * 2, height: s.height + pad), flipped: false) { _ in
            edge.draw(at: NSPoint(x: pad, y: pad / 2)); fill.draw(at: NSPoint(x: pad, y: pad / 2)); return true
        }
        let n = SKSpriteNode(texture: SKTexture(image: img), size: img.size)
        n.zPosition = 30; n.alpha = 0
        n.position = CGPoint(x: scene.size.width / 2, y: y)
        scene.addChild(n)
        for i in banners.indices where banners[i].age < banners[i].hold { banners[i].age = banners[i].hold } // fade the previous one out immediately
        banners.append(Banner(node: n, hold: hold))
    }

    private func updateBanners(_ dt: Double) {
        for i in banners.indices {
            banners[i].age += dt
            let b = banners[i], out = max(0, (b.age - b.hold) / 0.25)
            let pop = 1 - exp(-b.age * 14) * cos(b.age * 20) // slight overshoot when popping in
            b.node.setScale(pop * (1 + out * 0.3))
            b.node.alpha = max(0, min(1, b.age * 9) * (1 - out)) * min(1, strength + 0.45)
            if out >= 1 { b.node.removeFromParent() }
        }
        banners.removeAll { $0.age > $0.hold + 0.25 }
    }
}
