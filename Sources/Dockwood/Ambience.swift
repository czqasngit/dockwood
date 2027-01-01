import SpriteKit

/// Weather that isn't made of falling particles: lightning, fog, sunshine and starry nights.
/// Each lives in its own layer that fades in and out when the weather changes.
final class Ambience {
    private unowned let scene: SKScene
    private let dot: SKTexture
    private var size: CGSize { scene.size }
    private var clock = Double.random(in: 0...50)
    var ground = Ground(minX: 0, maxX: 0, y: 0, isDock: false)
    var onThunder: (() -> Void)?

    private let fog = SKNode(), sun = SKNode(), night = SKNode(), storm = SKNode(), spring = SKNode()
    private var built = Set<Weather>()

    init(scene: SKScene, dot: SKTexture) {
        self.scene = scene; self.dot = dot
        for n in [fog, sun, night, storm, spring] { n.alpha = 0; n.zPosition = 5; scene.addChild(n) }
    }

    func update(_ dt: Double, weather: Weather, density: Density, previous: Weather) {
        clock += dt
        let strength = density.alpha / 0.7
        for (n, w) in [(fog, Weather.fog), (sun, .sunny), (night, .starry), (storm, .storm), (spring, .spring)] {
            let on = weather == w || (w == .sunny && weather == .spring) // sunbeams and butterflies belong to both
            if on, built.insert(w).inserted { build(w) }
            n.alpha += ((on ? min(1.25, strength) : 0) - n.alpha) * min(1, dt * 0.8)
            n.isHidden = n.alpha < 0.01
        }
        if !fog.isHidden { updateFog(dt) }
        if !sun.isHidden { updateSun(dt) }
        if !spring.isHidden { updateSpring(dt) }
        if !night.isHidden { updateNight(dt) }
        if !storm.isHidden { updateStorm(dt, active: weather == .storm) }
        updateRainbow(dt, show: weather == .sunny && previous.isWet)
    }

    private func build(_ w: Weather) {
        switch w {
        case .fog: buildFog()
        case .sunny: buildSun()
        case .starry: buildNight()
        case .storm: buildStorm()
        case .spring: buildSpring()
        default: break
        }
    }

    // MARK: Fog

    private var banks: [(node: SKSpriteNode, speed: Double, level: Double, phase: Double)] = []

    private func buildFog() {
        for i in 0..<9 {
            let t = WeatherScene.texture(CGSize(width: 256, height: 96), scale: 1) { c, s in
                let g = CGGradient(colorsSpace: nil, colors: [CGColor(red: 0.95, green: 0.97, blue: 1, alpha: 0.17), CGColor(red: 0.93, green: 0.96, blue: 1, alpha: 0)] as CFArray, locations: nil)!
                for _ in 0..<26 { // many soft puffs make an uneven bank
                    let r = Double.random(in: 14...40), u = Double.random(in: -1...1)
                    let p = CGPoint(x: s.width / 2 + u * (s.width / 2 - r), y: s.height / 2 + .random(in: -1...1) * (s.height / 2 - r) * (1 - abs(u) * 0.6))
                    c.drawRadialGradient(g, startCenter: p, startRadius: 0, endCenter: p, endRadius: r, options: [])
                }
            }
            let n = SKSpriteNode(texture: t), level = Double(i) / 8
            n.position.x = Double.random(in: 0...Double(size.width))
            n.zPosition = Double(i) * 0.1
            fog.addChild(n)
            banks.append((n, .random(in: 5...15) * (Bool.random() ? 1 : -1), level, .random(in: 0...6)))
        }
    }

    private func updateFog(_ dt: Double) {
        let w = Double(size.width), h = Double(size.height)
        for b in banks {
            let bw = w * (0.55 + 0.3 * b.level)
            b.node.size = CGSize(width: bw, height: h * (0.2 + 0.12 * b.level))
            // Thickest near the ground, thin higher up, so text in the middle of the screen stays readable
            b.node.position.y = ground.y + h * (0.02 + 0.5 * b.level * b.level) + sin(clock * 0.12 + b.phase) * 14
            b.node.alpha = (0.75 - 0.5 * b.level) * (0.85 + 0.15 * sin(clock * 0.2 + b.phase))
            b.node.position.x += b.speed * dt
            if b.node.position.x > w + bw / 2 { b.node.position.x = -bw / 2 }
            if b.node.position.x < -bw / 2 { b.node.position.x = w + bw / 2 }
        }
    }

    // MARK: Sunshine

    private var rays: [(node: SKSpriteNode, angle: Double, phase: Double)] = []
    private var motes: [(node: SKSpriteNode, phase: Double)] = []
    private struct Butterfly { let body: SKNode, left: SKSpriteNode, right: SKSpriteNode; var x = 0.0, y = 0.0, heading = 0.0, phase = 0.0, home = 0.0 }
    private var butterflies: [Butterfly] = []

    private func buildSun() {
        let ray = WeatherScene.texture(CGSize(width: 128, height: 512), scale: 1) { c, s in
            let g = CGGradient(colorsSpace: nil, colors: [CGColor(red: 1, green: 0.93, blue: 0.7, alpha: 0), CGColor(red: 1, green: 0.93, blue: 0.7, alpha: 1), CGColor(red: 1, green: 0.93, blue: 0.7, alpha: 0)] as CFArray, locations: [0, 0.5, 1])!
            c.move(to: CGPoint(x: s.width * 0.44, y: s.height)); c.addLine(to: CGPoint(x: s.width * 0.56, y: s.height)); c.addLine(to: CGPoint(x: s.width, y: 0)); c.addLine(to: .zero); c.closePath(); c.clip()
            for i in 0..<128 { // widen and fade with distance
                let y = Double(i) * 4, k = 1 - y / s.height, half = s.width * (0.06 + 0.44 * k)
                c.saveGState(); c.clip(to: CGRect(x: 0, y: y, width: s.width, height: 4)); c.setAlpha(pow(1 - k, 1.3))
                c.drawLinearGradient(g, start: CGPoint(x: s.width / 2 - half, y: 0), end: CGPoint(x: s.width / 2 + half, y: 0), options: [])
                c.restoreGState()
            }
        }
        for i in 0..<5 {
            let n = SKSpriteNode(texture: ray)
            n.anchorPoint = CGPoint(x: 0.5, y: 1)
            sun.addChild(n)
            rays.append((n, 0.32 + Double(i) * 0.2, .random(in: 0...6)))
        }
        for _ in 0..<26 {
            let n = SKSpriteNode(texture: dot, size: CGSize(width: 5, height: 5))
            n.color = NSColor(srgbRed: 1, green: 0.9, blue: 0.6, alpha: 1); n.colorBlendFactor = 1
            n.position = CGPoint(x: .random(in: 0...size.width), y: .random(in: 0...size.height))
            sun.addChild(n)
            motes.append((n, .random(in: 0...6)))
        }
        for (i, c) in [(0xFFB547, 0xE8702A), (0x8FC7FF, 0x3F78D8), (0xFFB3D1, 0xE0608F), (0xFFF2B0, 0xE6BC3C)].enumerated() {
            let wing = WeatherScene.texture(CGSize(width: 24, height: 32)) { cx, _ in
                func col(_ h: Int, _ a: Double = 1) -> CGColor { CGColor(srgbRed: Double(h >> 16 & 255) / 255, green: Double(h >> 8 & 255) / 255, blue: Double(h & 255) / 255, alpha: a) }
                let p = CGMutablePath()
                p.move(to: CGPoint(x: 1, y: 15)); p.addCurve(to: CGPoint(x: 20, y: 29), control1: CGPoint(x: 3, y: 25), control2: CGPoint(x: 13, y: 32)); p.addCurve(to: CGPoint(x: 13, y: 14), control1: CGPoint(x: 25, y: 24), control2: CGPoint(x: 21, y: 15))
                p.addCurve(to: CGPoint(x: 12, y: 2), control1: CGPoint(x: 20, y: 11), control2: CGPoint(x: 18, y: 2)); p.addCurve(to: CGPoint(x: 1, y: 15), control1: CGPoint(x: 6, y: 1.5), control2: CGPoint(x: 2, y: 8))
                cx.addPath(p); cx.setFillColor(col(c.0)); cx.fillPath()
                cx.addPath(p); cx.setStrokeColor(col(c.1)); cx.setLineWidth(1.6); cx.strokePath()
                cx.setFillColor(col(0xFFFFFF, 0.8)); cx.fillEllipse(in: CGRect(x: 14.5, y: 22, width: 3.4, height: 3.4)); cx.fillEllipse(in: CGRect(x: 10, y: 6, width: 2.8, height: 2.8))
            }
            var b = Butterfly(body: SKNode(), left: SKSpriteNode(texture: wing), right: SKSpriteNode(texture: wing))
            for w in [b.left, b.right] { w.anchorPoint = CGPoint(x: 0.04, y: 0.5); w.size = CGSize(width: 9, height: 12); b.body.addChild(w) }
            let trunk = SKSpriteNode(color: NSColor(srgbRed: 0.28, green: 0.2, blue: 0.2, alpha: 1), size: CGSize(width: 1.4, height: 7)); trunk.zPosition = 1
            b.body.addChild(trunk)
            b.home = (Double(i) + 0.5) / 4; b.phase = .random(in: 0...6)
            b.x = b.home * Double(size.width); b.y = ground.y + 120
            sun.addChild(b.body)
            butterflies.append(b)
        }
    }

    private func updateSun(_ dt: Double) {
        let w = Double(size.width), h = Double(size.height)
        for r in rays {
            r.node.position = CGPoint(x: -20, y: h + 30)
            r.node.zRotation = r.angle + sin(clock * 0.05 + r.phase) * 0.05
            r.node.size = CGSize(width: h * 0.42, height: h * 1.35)
            r.node.alpha = 0.13 * (0.65 + 0.35 * sin(clock * 0.27 + r.phase * 2))
        }
        for m in motes {
            m.node.position.x += (6 + sin(clock * 0.5 + m.phase) * 8) * dt
            m.node.position.y += (cos(clock * 0.4 + m.phase * 2) * 7 + 2) * dt
            if m.node.position.x > w + 5 { m.node.position.x = -5 }
            if m.node.position.y > h + 5 { m.node.position.y = 0 }
            m.node.alpha = 0.18 + 0.32 * max(0, sin(clock * 0.8 + m.phase * 3))
        }
        for i in butterflies.indices {
            // Fluttery flight: wander around a slowly moving target, bobbing with every wing beat
            let t = clock * 0.16 + butterflies[i].phase * 3
            let tx = (butterflies[i].home + 0.2 * sin(t) + 0.08 * sin(t * 2.7)) * w, ty = ground.y + 105 + 70 * sin(t * 1.9) + 40 * sin(t * 4.3)
            let dx = (tx - butterflies[i].x) * 0.9, dy = (ty - butterflies[i].y) * 1.2
            butterflies[i].x += (dx + sin(clock * 3.1 + butterflies[i].phase) * 16) * dt
            butterflies[i].y += (dy + sin(clock * 9 + butterflies[i].phase) * 26) * dt
            let want = max(-1.1, min(1.1, -dx * 0.03))
            butterflies[i].heading += (want - butterflies[i].heading) * min(1, 3 * dt)
            let b = butterflies[i], flap = 0.25 + 0.75 * abs(cos(clock * (8 + b.home * 3) + b.phase))
            b.body.position = CGPoint(x: b.x, y: b.y); b.body.zRotation = b.heading
            b.left.xScale = -flap; b.right.xScale = flap
        }
    }

    // MARK: Spring

    private struct Bee { let body: SKNode, wing: SKSpriteNode; var x = 0.0, y = 0.0, tx = 0.0, ty = 0.0, stay = 0.0 }
    private var bees: [Bee] = []
    private struct Swallow { let node: SKNode, wings: [SKSpriteNode]; var x = 0.0, y = 0.0, lag = 0.0 }
    private var swallows: [Swallow] = [], nextFlock = 4.0, flight = -1.0, flightDir = 1.0, flightY = 0.0

    private func buildSpring() {
        func col(_ h: UInt32, _ a: Double = 1) -> CGColor { CGColor(srgbRed: Double(h >> 16 & 255) / 255, green: Double(h >> 8 & 255) / 255, blue: Double(h & 255) / 255, alpha: a) }
        let body = WeatherScene.texture(CGSize(width: 22, height: 16)) { c, _ in
            let p = CGPath(ellipseIn: CGRect(x: 2, y: 2, width: 16, height: 11), transform: nil)
            c.addPath(p); c.setFillColor(col(0xFFCB3D)); c.fillPath()
            c.saveGState(); c.addPath(p); c.clip(); c.setFillColor(col(0x3A2A1C)); for x in [5.5, 10.0] { c.fill(CGRect(x: x, y: 0, width: 2.4, height: 16)) }; c.restoreGState()
            c.addPath(p); c.setStrokeColor(col(0x6B4512)); c.setLineWidth(0.9); c.strokePath()
            c.setFillColor(col(0x2A1C14)); c.fillEllipse(in: CGRect(x: 14.4, y: 7, width: 2, height: 2.6))
            c.move(to: CGPoint(x: 16, y: 11.5)); c.addQuadCurve(to: CGPoint(x: 20, y: 14.5), control: CGPoint(x: 17, y: 14)); c.strokePath()
        }
        let wing = WeatherScene.texture(CGSize(width: 12, height: 14)) { c, _ in
            let p = CGPath(ellipseIn: CGRect(x: 2, y: 1, width: 8, height: 12), transform: nil)
            c.addPath(p); c.setFillColor(col(0xEAF5FF, 0.8)); c.fillPath(); c.addPath(p); c.setStrokeColor(col(0x8EA9C2, 0.8)); c.setLineWidth(0.7); c.strokePath()
        }
        for _ in 0..<4 {
            let n = SKNode(), b = SKSpriteNode(texture: body, size: CGSize(width: 12, height: 8.7)), w = SKSpriteNode(texture: wing, size: CGSize(width: 6.5, height: 7.6))
            w.anchorPoint = CGPoint(x: 0.5, y: 0); w.position = CGPoint(x: -1, y: 2.5); n.addChild(b); n.addChild(w); spring.addChild(n)
            var q = Bee(body: n, wing: w)
            q.x = .random(in: 0...Double(size.width)); q.y = ground.y + 60; q.tx = q.x; q.ty = q.y
            bees.append(q)
        }
        let torso = WeatherScene.texture(CGSize(width: 44, height: 14)) { c, _ in // flies to the right
            let p = CGMutablePath()
            p.move(to: CGPoint(x: 42, y: 7)); p.addQuadCurve(to: CGPoint(x: 18, y: 8), control: CGPoint(x: 32, y: 14)); p.addLine(to: CGPoint(x: 0, y: 12)); p.addLine(to: CGPoint(x: 13, y: 7)); p.addLine(to: CGPoint(x: 1, y: 2)); p.addQuadCurve(to: CGPoint(x: 42, y: 7), control: CGPoint(x: 30, y: 0))
            c.addPath(p); c.setFillColor(col(0x2C3C63)); c.fillPath()
            c.setFillColor(col(0xF6EFE6)); c.fillEllipse(in: CGRect(x: 20, y: 2.4, width: 15, height: 4.4)); c.setFillColor(col(0xC9533E)); c.fillEllipse(in: CGRect(x: 34, y: 4, width: 4.5, height: 3.6))
        }
        let blade = WeatherScene.texture(CGSize(width: 26, height: 34)) { c, _ in
            let p = CGMutablePath()
            p.move(to: CGPoint(x: 24, y: 1)); p.addQuadCurve(to: CGPoint(x: 1, y: 33), control: CGPoint(x: 21, y: 24)); p.addQuadCurve(to: CGPoint(x: 12, y: 1), control: CGPoint(x: 5, y: 15)); p.closeSubpath()
            c.addPath(p); c.setFillColor(col(0x3A4E7E)); c.fillPath(); c.addPath(p); c.setStrokeColor(col(0xAFC0E4, 0.5)); c.setLineWidth(0.6); c.strokePath()
        }
        for i in 0..<3 {
            let n = SKNode(), b = SKSpriteNode(texture: torso, size: CGSize(width: 24, height: 7.6))
            let ws = (0..<2).map { _ in let w = SKSpriteNode(texture: blade, size: CGSize(width: 12, height: 16)); w.anchorPoint = CGPoint(x: 0.7, y: 0.02); w.position = CGPoint(x: 3, y: 0); return w }
            ws[1].zPosition = 1; b.zPosition = 0.5
            n.addChild(b); ws.forEach { n.addChild($0) }; n.isHidden = true; n.setScale(1 - 0.16 * Double(i)); spring.addChild(n)
            swallows.append(Swallow(node: n, wings: ws, lag: Double(i) * 0.45))
        }
    }

    private func updateSpring(_ dt: Double) {
        let w = Double(size.width), h = Double(size.height)
        for i in bees.indices {
            bees[i].stay -= dt
            if bees[i].stay < 0 { // on to the next flower; they stay low, close to the blossoms
                bees[i].stay = .random(in: 1.5...5)
                let far = Double.random(in: 0...1) < 0.2 ? 500.0 : 120
                bees[i].tx = min(max(bees[i].x + .random(in: -far...far), ground.minX + 20), max(ground.minX + 21, ground.maxX - 20)); bees[i].ty = ground.y + .random(in: 20...46)
            }
            let b = bees[i], ph = Double(i) * 2.1, vx = max(-130, min(130, (b.tx - b.x) * 1.9)), vy = (b.ty - b.y) * 2.2 + abs(vx) * 0.25
            bees[i].x += (vx + sin(clock * 5.3 + ph) * 13) * dt; bees[i].y += (vy + sin(clock * 7.1 + ph * 2) * 17) * dt
            b.body.position = CGPoint(x: b.x, y: b.y)
            if abs(vx) > 8 { b.body.xScale = vx > 0 ? 1 : -1 }
            b.body.zRotation = -vx * 0.0016
            b.wing.zRotation = 0.35 + sin(clock * 70 + ph) * 0.5
        }
        // Swallows are back: a few dart across the sky every now and then
        if flight < 0 {
            nextFlock -= dt
            if nextFlock < 0 { nextFlock = .random(in: 11...26); flight = 0; flightDir = Bool.random() ? 1 : -1; flightY = h * .random(in: 0.62...0.86) }
        } else {
            flight += dt
            if flight > 9 { flight = -1 }
        }
        for s in swallows {
            let t = flight - s.lag
            s.node.isHidden = flight < 0 || t < 0
            guard !s.node.isHidden else { continue }
            func at(_ t: Double) -> CGPoint { // swoops down and up again
                let u = t / 7
                return CGPoint(x: flightDir > 0 ? -60 + u * (w + 120) : w + 60 - u * (w + 120), y: flightY - 130 * sin(u * .pi) + 34 * sin(t * 2.1 + s.lag * 3))
            }
            let p = at(t), q = at(t + 0.05), k = abs(s.node.yScale)
            s.node.position = p; s.node.xScale = flightDir * k
            s.node.zRotation = atan2(q.y - p.y, abs(q.x - p.x)) * flightDir
            let glide = sin(t * 1.7 + s.lag * 5) > 0.25, a = glide ? 0.3 : sin(t * 21)
            s.wings[0].yScale = a; s.wings[1].yScale = a * 0.8 + 0.1
        }
    }

    private var rainbow: SKSpriteNode?, rainbowAge = 0.0

    /// Sunshine right after rain brings a rainbow for a while
    private func updateRainbow(_ dt: Double, show: Bool) {
        guard show else { rainbow?.alpha -= dt * 0.5; if let r = rainbow, r.alpha <= 0 { r.removeFromParent(); rainbow = nil }; rainbowAge = 0; return }
        rainbowAge += dt
        if rainbow == nil, rainbowAge < 1 {
            let t = WeatherScene.texture(CGSize(width: 1024, height: 512), scale: 1) { c, _ in
                let bands: [(Double, Double, Double)] = [(1, 0.42, 0.42), (1, 0.68, 0.36), (1, 0.92, 0.45), (0.5, 0.9, 0.55), (0.42, 0.76, 1), (0.55, 0.55, 1), (0.8, 0.55, 0.98)]
                for k in 0..<56 { // blend the bands into each other
                    let u = Double(k) / 55 * 6, i = min(Int(u), 5), f = u - Double(i), a = bands[i], b = bands[i + 1], edge = sin(Double(k) / 55 * .pi)
                    c.setStrokeColor(CGColor(srgbRed: a.0 + (b.0 - a.0) * f, green: a.1 + (b.1 - a.1) * f, blue: a.2 + (b.2 - a.2) * f, alpha: pow(edge, 0.6)))
                    c.setLineWidth(1.3); c.addArc(center: CGPoint(x: 512, y: 0), radius: 500 - Double(k), startAngle: 0, endAngle: .pi, clockwise: false); c.strokePath()
                }
            }
            let n = SKSpriteNode(texture: t); n.anchorPoint = CGPoint(x: 0.5, y: 0); n.alpha = 0; n.zPosition = 4
            scene.addChild(n); rainbow = n
        }
        guard let r = rainbow else { return }
        let w = Double(size.width) * 0.8
        r.size = CGSize(width: w, height: w / 2); r.position = CGPoint(x: Double(size.width) * 0.55, y: ground.y - 10)
        r.alpha = 0.34 * min(1, rainbowAge / 6) * min(1, max(0, (75 - rainbowAge) / 15))
        if rainbowAge > 75 { r.removeFromParent(); rainbow = nil }
    }

    // MARK: Starry night

    private var stars: [(node: SKSpriteNode, u: Double, v: Double, phase: Double, big: Double)] = []
    private var flies: [(node: SKSpriteNode, home: Double, phase: Double)] = []
    private var meteor: SKSpriteNode!, meteorLife = 0.0, nextMeteor = 3.0, meteorV = CGVector.zero

    private func buildNight() {
        for _ in 0..<70 {
            let big = pow(Double.random(in: 0...1), 3), d = 3.5 + 6 * big
            let n = SKSpriteNode(texture: dot, size: CGSize(width: d, height: d))
            n.color = [NSColor.white, NSColor(srgbRed: 0.78, green: 0.88, blue: 1, alpha: 1), NSColor(srgbRed: 1, green: 0.92, blue: 0.75, alpha: 1)].randomElement()!; n.colorBlendFactor = 1
            night.addChild(n)
            stars.append((n, .random(in: 0...1), pow(.random(in: 0...1), 1.5), .random(in: 0...6), big))
        }
        for i in 0..<16 {
            let n = SKSpriteNode(texture: WeatherScene.glow, size: CGSize(width: 26, height: 26))
            n.color = NSColor(srgbRed: 0.85, green: 1, blue: 0.45, alpha: 1); n.colorBlendFactor = 1
            let core = SKSpriteNode(texture: dot, size: CGSize(width: 5, height: 5)); core.color = NSColor(srgbRed: 1, green: 1, blue: 0.78, alpha: 1); core.colorBlendFactor = 1
            n.addChild(core); night.addChild(n)
            flies.append((n, (Double(i) + 0.5) / 16, .random(in: 0...20)))
        }
        meteor = SKSpriteNode(texture: WeatherScene.texture(CGSize(width: 200, height: 6)) { c, s in
            c.addPath({ let p = CGMutablePath(); p.move(to: CGPoint(x: 0, y: 3)); p.addLine(to: CGPoint(x: s.width - 3, y: 5)); p.addQuadCurve(to: CGPoint(x: s.width - 3, y: 1), control: CGPoint(x: s.width + 1, y: 3)); p.closeSubpath(); return p }()); c.clip()
            c.drawLinearGradient(CGGradient(colorsSpace: nil, colors: [CGColor(red: 0.8, green: 0.9, blue: 1, alpha: 0), CGColor(red: 1, green: 1, blue: 1, alpha: 1)] as CFArray, locations: nil)!, start: .zero, end: CGPoint(x: s.width, y: 0), options: [])
        })
        meteor.anchorPoint = CGPoint(x: 1, y: 0.5); meteor.isHidden = true
        night.addChild(meteor)
    }

    private func updateNight(_ dt: Double) {
        let w = Double(size.width), h = Double(size.height)
        for s in stars {
            s.node.position = CGPoint(x: s.u * w, y: h * (1 - 0.55 * s.v))
            s.node.alpha = (0.35 + 0.45 * s.big) * (1 - 0.6 * s.v) * (0.65 + 0.35 * sin(clock * (0.8 + s.phase * 0.35) + s.phase * 9))
        }
        for f in flies {
            let t = clock * 0.22 + f.phase
            f.node.position = CGPoint(x: (f.home + 0.05 * sin(t) + 0.025 * sin(t * 2.3)) * w, y: ground.y + 62 + 42 * sin(t * 1.4 + f.phase) + 16 * sin(t * 3.7))
            f.node.alpha = pow(max(0, sin(clock * 0.9 + f.phase * 2.1)), 1.5) * 0.9
        }
        nextMeteor -= dt
        if nextMeteor < 0 {
            nextMeteor = .random(in: 7...18); meteorLife = 0.9
            let a = Double.random(in: 0.3...0.6), s = Bool.random() ? 1.0 : -1.0, v = Double.random(in: 620...900)
            meteorV = CGVector(dx: cos(a) * v * s, dy: -sin(a) * v)
            meteor.position = CGPoint(x: w * (s > 0 ? .random(in: 0.05...0.6) : .random(in: 0.4...0.95)), y: h * .random(in: 0.78...0.97))
            meteor.zRotation = atan2(meteorV.dy, meteorV.dx); meteor.size = CGSize(width: .random(in: 110...190), height: 4)
        }
        meteor.isHidden = meteorLife <= 0
        if meteorLife > 0 {
            meteorLife -= dt
            meteor.position.x += meteorV.dx * dt; meteor.position.y += meteorV.dy * dt
            meteor.alpha = 0.85 * sin(max(0, meteorLife) / 0.9 * .pi)
        }
    }

    // MARK: Thunderstorm

    private var veil: SKSpriteNode!, sky: SKSpriteNode!, bolt: SKShapeNode!, halo: SKShapeNode!
    private var nextBolt = 4.0, boltAge = 9.0

    private func buildStorm() {
        veil = SKSpriteNode(color: NSColor(srgbRed: 0.1, green: 0.13, blue: 0.22, alpha: 1), size: size); veil.alpha = 0.1 // slightly gloomy
        sky = SKSpriteNode(texture: WeatherScene.glow); sky.color = NSColor(srgbRed: 0.82, green: 0.88, blue: 1, alpha: 1); sky.colorBlendFactor = 1; sky.alpha = 0
        halo = SKShapeNode(); halo.strokeColor = NSColor(srgbRed: 0.62, green: 0.74, blue: 1, alpha: 0.35); halo.lineWidth = 7; halo.lineCap = .round; halo.lineJoin = .round; halo.alpha = 0
        bolt = SKShapeNode(); bolt.strokeColor = NSColor(srgbRed: 0.95, green: 0.97, blue: 1, alpha: 1); bolt.lineWidth = 2.2; bolt.lineCap = .round; bolt.lineJoin = .round; bolt.alpha = 0
        for (i, n) in [veil!, sky!, halo!, bolt!].enumerated() { n.zPosition = Double(i); storm.addChild(n) }
    }

    /// One soft flash at a time, seconds apart and never strobing, so it stays comfortable to look at
    private func updateStorm(_ dt: Double, active: Bool) {
        let w = Double(size.width), h = Double(size.height)
        veil.size = size; veil.position = CGPoint(x: w / 2, y: h / 2)
        nextBolt -= dt; boltAge += dt
        if active, nextBolt < 0 {
            nextBolt = .random(in: 9...22); boltAge = 0
            let x0 = w * .random(in: 0.08...0.92)
            let p = CGMutablePath()
            func strike(_ x: Double, _ y: Double, _ to: Double, _ drift: Double) {
                var x = x, y = y
                p.move(to: CGPoint(x: x, y: y))
                while y > to {
                    y -= .random(in: 18...42); x += .random(in: -26...26) + drift
                    p.addLine(to: CGPoint(x: x, y: y))
                    if drift == 0, Double.random(in: 0...1) < 0.16 { strike(x, y, y - .random(in: 60...150), Bool.random() ? 15 : -15); p.move(to: CGPoint(x: x, y: y)) }
                }
            }
            strike(x0, h + 10, h * .random(in: 0.5...0.66), 0)
            bolt.path = p; halo.path = p
            sky.position = CGPoint(x: x0, y: h); sky.size = CGSize(width: w * 0.9, height: h * 1.1)
            onThunder?()
        }
        let rise = min(1, boltAge / 0.07)
        bolt.alpha = 0.75 * rise * exp(-boltAge * 4.5); halo.alpha = rise * exp(-boltAge * 4.5)
        sky.alpha = 0.3 * min(1, boltAge / 0.14) * exp(-boltAge * 2.6)
    }
}
