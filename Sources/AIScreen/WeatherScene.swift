import simd
import SpriteKit

/// Until its first frame is on screen an SKView is a solid light rectangle that would cover the whole desktop,
/// for as long as it stays paused (started behind the lock screen, for example). This keeps it practically invisible until it has drawn.
/// SKView doesn't honour its own alphaValue, hence a view around it; and at exactly 0 it would never be asked to draw.
final class WeatherHolder: NSView {
    fileprivate static let enough = 8

    init(_ view: SKView) {
        super.init(frame: view.frame)
        wantsLayer = true
        alphaValue = 0.01
        view.autoresizingMask = [.width, .height]
        addSubview(view)
    }
    required init?(coder: NSCoder) { fatalError() }
}

/// Full-screen rain and snow. Particles are recycled, so no nodes are created over time.
final class WeatherScene: SKScene {
    private struct Particle {
        var node: SKSpriteNode
        var vx = 0.0, vy = 0.0, phase = 0.0, depth = 0.0
        var tumble: Flake3D.Tumble?
        var kind: Weather = .none
        var active = false
    }
    private struct Splash { var node: SKSpriteNode; var vx = 0.0, vy = 0.0, life = 0.0, span = 0.36, gravity = 420.0 }

    var weather: Weather = .none { didSet { if weather != oldValue { previous = oldValue } } }
    private var previous: Weather = .none
    private(set) lazy var ambience = Ambience(scene: self, dot: sparkTex)
    var density: Density = .light
    var ground = Ground(minX: 0, maxX: 0, y: 0, isDock: false)
    /// Umbrella positions (centre x, top y, half width); raindrops splash on them
    var umbrellas: [(x: Double, y: Double, half: Double)] = []
    var onHit: ((Weather, Double) -> Void)?
    /// Top edges of windows; part of what falls lands on them
    var ledges: [Ledge] = []
    var onLedge: ((Weather, Int, Double) -> Void)?
    /// Height of the snow on the Dock (nil) or on a window
    var snowDepth: (Int?, Double) -> Double = { _, _ in 0 }

    private(set) lazy var fireworks = Fireworks(scene: self, texture: sparkTex)
    /// Moment to count down to
    var countdownTo: Date?
    var onZero: (() -> Void)?
    private var shown = -1

    /// Leaves and petals that came to rest on the Dock
    private struct Litter { let node: SKSpriteNode; var life = 0.0, vx = 0.0, blown = false; var ledge: Int?, dx = 0.0, lift = 0.0 }
    private var litter: [Litter] = [], nextLitter = 0

    /// A flake that just touched down: tips over, lies on the snow for a moment, then sinks in and becomes part of it
    private struct Landed {
        let node: SKSpriteNode
        var age = 0.0, rest = 0.0, size = 0.0, alpha = 0.0, x = 0.0, slide = 0.0, active = false
        var ledge: Int?, from = simd_quatf(angle: 0, axis: [1, 0, 0]), to = simd_quatf(angle: 0, axis: [1, 0, 0])
    }
    private var landed: [Landed] = [], nextLanded = 0
    private var particles: [Particle] = []
    private var splashes: [Splash] = []
    private var nextSplash = 0
    private var last: TimeInterval = 0
    private var clock = 0.0

    private lazy var rainTex = Self.texture(CGSize(width: 3, height: 40)) { c, s in
        let g = CGGradient(colorsSpace: nil, colors: [CGColor(red: 0.62, green: 0.74, blue: 0.9, alpha: 1),
                                                      CGColor(red: 0.7, green: 0.82, blue: 0.96, alpha: 0)] as CFArray, locations: nil)!
        c.addPath(CGPath(roundedRect: CGRect(x: 0.75, y: 0, width: 1.5, height: s.height), cornerWidth: 0.75, cornerHeight: 0.75, transform: nil))
        c.clip()
        c.drawLinearGradient(g, start: .zero, end: CGPoint(x: 0, y: s.height), options: [])
    }
    private lazy var snowTex = Self.texture(CGSize(width: 24, height: 24)) { c, s in
        // A hint of blue-grey at the rim keeps it visible on white
        let g = CGGradient(colorsSpace: nil, colors: [CGColor(red: 1, green: 1, blue: 1, alpha: 1),
                                                      CGColor(red: 0.95, green: 0.975, blue: 1, alpha: 0.9),
                                                      CGColor(red: 0.6, green: 0.72, blue: 0.88, alpha: 0.35),
                                                      CGColor(red: 0.6, green: 0.72, blue: 0.88, alpha: 0)] as CFArray,
                           locations: [0, 0.4, 0.68, 1])!
        c.drawRadialGradient(g, startCenter: CGPoint(x: 12, y: 12), startRadius: 0, endCenter: CGPoint(x: 12, y: 12), endRadius: 12, options: [])
    }

    private lazy var sparkTex = Self.texture(CGSize(width: 32, height: 32)) { c, _ in
        let g = CGGradient(colorsSpace: nil, colors: [CGColor(gray: 1, alpha: 1), CGColor(gray: 1, alpha: 0.95), CGColor(gray: 1, alpha: 0.28), CGColor(gray: 1, alpha: 0)] as CFArray, locations: [0, 0.3, 0.55, 1])!
        c.drawRadialGradient(g, startCenter: CGPoint(x: 16, y: 16), startRadius: 0, endCenter: CGPoint(x: 16, y: 16), endRadius: 16, options: [])
    }
    private(set) lazy var flakeTex = Self.flakes(64)
    /// Lower resolution for small crystals, so fine branches don't turn into noise
    private(set) lazy var smallFlakeTex = Self.flakes(18)
    private static func flakes(_ size: Double) -> [SKTexture] { (0..<Snowflake.styles).map { i in
        let t = texture(CGSize(width: size, height: size)) { c, s in Snowflake.draw(i, in: c, size: s.width) }
        t.usesMipmaps = true // keeps the branches from flickering when scaled down
        return t
    } }

    /// Wide soft glow
    static let glow = texture(CGSize(width: 64, height: 64)) { c, _ in
        let g = CGGradient(colorsSpace: nil, colors: [CGColor(gray: 1, alpha: 0.75), CGColor(gray: 1, alpha: 0.28), CGColor(gray: 1, alpha: 0)] as CFArray, locations: [0, 0.4, 1])!
        c.drawRadialGradient(g, startCenter: CGPoint(x: 32, y: 32), startRadius: 0, endCenter: CGPoint(x: 32, y: 32), endRadius: 32, options: [])
    }

    static func texture(_ size: CGSize, scale k: Double = 2, _ draw: @escaping (CGContext, CGSize) -> Void) -> SKTexture {
        let c = CGContext(data: nil, width: Int(size.width * k), height: Int(size.height * k), bitsPerComponent: 8, bytesPerRow: 0,
                          space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.scaleBy(x: k, y: k)
        draw(c, size)
        return SKTexture(cgImage: c.makeImage()!)
    }

    fileprivate var drawn = 0

    override func didMove(to view: SKView) {
        backgroundColor = .clear
        scaleMode = .resizeFill
        guard particles.isEmpty else { return }
        for _ in 0..<Int(Double(Density.heavy.count) * Weather.storm.amount) {
            let n = SKSpriteNode()
            n.isHidden = true
            addChild(n)
            particles.append(Particle(node: n))
        }
        for _ in 0..<60 {
            let n = SKSpriteNode()
            n.isHidden = true
            addChild(n)
            litter.append(Litter(node: n))
        }
        for _ in 0..<90 {
            let n = SKSpriteNode()
            n.isHidden = true
            addChild(n)
            landed.append(Landed(node: n))
        }
        for _ in 0..<90 {
            let n = SKSpriteNode(texture: snowTex, size: CGSize(width: 3, height: 3))
            n.isHidden = true
            addChild(n)
            splashes.append(Splash(node: n))
        }
    }

    private func spawn(_ i: Int, scattered: Bool) {
        var p = particles[i]
        let z = Double.random(in: 0...1) // 0 far, 1 near
        p.depth = z
        p.kind = weather == .storm ? .rain : weather
        p.phase = .random(in: 0...(2 * .pi))
        let n = p.node
        p.tumble = nil
        n.shader = nil
        if weather == .spring { // mostly dandelion seeds, now and then a petal
            let seed = Double.random(in: 0...1) < 0.72, d = (seed ? 13 : 9) + 9 * z
            p.vy = -(9 + 13 * z); p.vx = 7 + 11 * z
            n.texture = (seed ? Foliage.seeds : Foliage.petals).randomElement()!
            n.size = CGSize(width: d, height: d); n.zRotation = 0
            if !seed { let t = Flake3D.Tumble(speed: 1.1); p.tumble = t; n.shader = Flake3D.leafShader; Flake3D.orient(n, t.orientation) }
            n.alpha = min(1, density.alpha * (0.8 + 0.5 * z))
        } else if weather == .wind || weather == .blossom {
            let leaf = weather == .wind, d = leaf ? 11 + 15 * z * .random(in: 0.7...1.2) : 9 + 12 * z * .random(in: 0.8...1.2)
            p.vy = leaf ? -(26 + 40 * z) : -(24 + 26 * z)
            p.vx = leaf ? 70 + 90 * z : 10 + 14 * z
            n.texture = (leaf ? Foliage.leaves : Foliage.petals).randomElement()!
            n.size = CGSize(width: d, height: d)
            n.zRotation = 0
            let t = Flake3D.Tumble(speed: leaf ? 1.9 : 1.4)
            p.tumble = t
            n.shader = Flake3D.leafShader
            Flake3D.orient(n, t.orientation)
            n.alpha = min(1, density.alpha * (0.75 + 0.5 * z))
        } else if weather.isWet {
            p.vy = -(620 + 520 * z) * (weather == .storm ? 1.2 : 1)
            p.vx = p.vy * (weather == .storm ? 0.24 : 0.09)
            n.texture = rainTex
            n.size = CGSize(width: 2 + z, height: 16 + 22 * z)
            n.zRotation = atan2(p.vy, p.vx) + .pi / 2
            n.alpha = density.alpha * (0.4 + 0.6 * z)
        } else {
            p.vy = -(24 + 44 * z)
            p.vx = 0
            // Soft specks in the distance, crystals with visible branches up close
            let crystal = z > 0.3
            // Many small ones, a few large ones
            let d = crystal ? 8 + 24 * pow((z - 0.3) / 0.7, 2.4) * .random(in: 0.75...1.15) : 3 + 6 * z
            n.texture = crystal ? (d < 15 ? smallFlakeTex : flakeTex).randomElement()! : snowTex
            n.size = CGSize(width: d, height: d)
            n.zRotation = 0
            if crystal {
                let t = Flake3D.Tumble(speed: 1.25 - 0.55 * z) // large ones turn more slowly
                p.tumble = t
                n.shader = Flake3D.shader
                Flake3D.orient(n, t.orientation)
            }
            n.alpha = min(1, density.alpha * (0.7 + 0.8 * z))
        }
        let top = Double(size.height)
        // Slanted rain and drifting leaves also have to enter from the side
        let slant = weather == .storm ? 0.24 * top : 0, drift = weather == .wind ? top * 1.6 : weather == .blossom ? top * 0.35 : weather == .spring ? top * 0.6 : 0
        n.position = CGPoint(x: .random(in: (-20 - drift)...(Double(size.width) + 100 + slant)),
                             y: scattered ? top + .random(in: 0...top) : top + .random(in: 10...60))
        p.active = true
        n.isHidden = false
        particles[i] = p
    }

    private func settle(_ p: Particle, at x: Double, on ledge: Ledge? = nil) {
        guard !litter.isEmpty else { return }
        let i = nextLitter
        nextLitter = (nextLitter + 1) % litter.count
        let n = litter[i].node, d = Double(p.node.size.width)
        n.texture = p.node.texture; n.size = p.node.size; n.shader = Flake3D.leafShader
        n.alpha = p.node.alpha; n.isHidden = false
        n.position = CGPoint(x: x, y: (ledge?.y ?? ground.y) + d * 0.13)
        litter[i].ledge = ledge?.id; litter[i].dx = x - (ledge?.left ?? 0); litter[i].lift = d * 0.13
        // Lying nearly flat, seen from the side
        Flake3D.orient(n, simd_quatf(angle: -.random(in: 1.15...1.35), axis: [1, 0, 0]) * simd_quatf(angle: .random(in: 0...6.28), axis: [0, 0, 1]))
        litter[i].life = .random(in: 18...55); litter[i].vx = 0; litter[i].blown = p.kind == .wind
    }

    private func updateLitter(_ dt: Double) {
        for i in litter.indices where litter[i].life > 0 {
            litter[i].life -= dt * ([.wind, .blossom, .spring].contains(weather) ? 1 : 4)
            let n = litter[i].node
            if let id = litter[i].ledge, litter[i].life >= 2 { // stay on the window while it moves; let go when it is covered or closed
                if let l = ledges.first(where: { $0.id == id }), l.spans.contains(where: { $0.contains(l.left + litter[i].dx) }) {
                    n.position = CGPoint(x: l.left + litter[i].dx, y: l.y + litter[i].lift)
                } else { litter[i].life = 1; litter[i].blown = true }
            }
            if litter[i].life < 2 { // a gust picks it up, or it simply fades
                if litter[i].blown { litter[i].vx += 130 * dt; n.position.x += litter[i].vx * dt; n.position.y += litter[i].vx * 0.16 * dt; n.zRotation -= 2.5 * dt }
                n.alpha = min(n.alpha, max(0, litter[i].life / 2))
            }
            if litter[i].life <= 0 { n.isHidden = true; n.zRotation = 0 }
        }
    }

    private func land(_ p: Particle, at x: Double, on ledge: Ledge? = nil, drift: Double) {
        guard !landed.isEmpty else { return }
        let i = nextLanded, n = landed[i].node, crystal = p.tumble != nil
        nextLanded = (nextLanded + 1) % landed.count
        n.texture = p.node.texture; n.size = p.node.size; n.shader = crystal ? Flake3D.shader : nil
        n.isHidden = false
        landed[i].active = true; landed[i].age = 0; landed[i].rest = crystal ? .random(in: 0.9...3) : .random(in: 0.3...1)
        landed[i].size = Double(p.node.size.width); landed[i].alpha = Double(p.node.alpha)
        landed[i].ledge = ledge?.id; landed[i].x = x - (ledge?.left ?? 0); landed[i].slide = drift * 0.35
        if let t = p.tumble {
            // Lies down the short way round from however it was tilted when it arrived
            let q = t.orientation, flat = simd_quatf(angle: -.random(in: 1.05...1.3), axis: simd_normalize([1, .random(in: -0.25...0.25), 0])) * simd_quatf(angle: .random(in: 0...1), axis: [0, 0, 1])
            landed[i].from = q; landed[i].to = flat
            if landed[i].size > 11 { puff(at: x, (ledge?.y ?? ground.y) + snowDepth(ledge?.id, x), landed[i].size) }
        }
        updateLanded(i, 0)
    }

    private func updateLanded(_ i: Int, _ dt: Double) {
        landed[i].age += dt
        let f = landed[i], n = f.node, tip = 0.45, sink = 1.1
        var left = 0.0, base = ground.y
        if let id = f.ledge {
            guard let l = ledges.first(where: { $0.id == id }), l.spans.contains(where: { $0.contains(l.left + f.x) }) else { landed[i].active = false; n.isHidden = true; return }
            left = l.left; base = l.y
        }
        func ease(_ t: Double) -> Double { let c = max(0, min(1, t)); return c * c * (3 - 2 * c) }
        let down = ease(f.age / tip), melt = ease((f.age - tip - f.rest) / sink)
        landed[i].x += f.slide * (1 - down) * dt // momentum carries it on a little
        let x = left + f.x, d = f.size * (1 - 0.45 * melt)
        // Gives a little in the soft snow, then sinks; the snow in front hides the lower part
        let dip = sin(min(1, f.age / tip) * .pi) * 0.8
        n.position = CGPoint(x: x, y: base + snowDepth(f.ledge, x) + f.size * mix(0.3, 0.1, down) - dip - melt * f.size * 0.3)
        n.size = CGSize(width: d, height: d)
        n.alpha = f.alpha * (1 - melt)
        if n.shader != nil { Flake3D.orient(n, simd_slerp(f.from, f.to, Float(down))) }
        if melt >= 1 { landed[i].active = false; n.isHidden = true }
    }

    /// Loose powder thrown up by a large flake
    private func puff(at x: Double, _ y: Double, _ size: Double) {
        for _ in 0..<(size > 20 ? 4 : 2) {
            let s = nextSplash
            nextSplash = (nextSplash + 1) % splashes.count
            splashes[s].vx = .random(in: -16...16); splashes[s].vy = .random(in: 9...24)
            splashes[s].span = 0.75; splashes[s].life = 0.75; splashes[s].gravity = 46
            splashes[s].node.position = CGPoint(x: x + .random(in: -size...size) * 0.25, y: y + 1)
            splashes[s].node.isHidden = false
        }
    }

    private func splash(at x: Double, _ y: Double, scale: Double) {
        for _ in 0..<3 {
            let s = nextSplash
            nextSplash = (nextSplash + 1) % splashes.count
            splashes[s].vx = .random(in: -46...46)
            splashes[s].vy = .random(in: 45...115) * scale
            splashes[s].life = 0.36; splashes[s].span = 0.36; splashes[s].gravity = 420
            splashes[s].node.position = CGPoint(x: x, y: y)
            splashes[s].node.isHidden = false
        }
    }

    override func update(_ t: TimeInterval) {
        let dt = last == 0 ? 1.0 / 60 : min(t - last, 0.05)
        last = t
        if drawn < WeatherHolder.enough { drawn += 1; if drawn == WeatherHolder.enough { view?.superview?.alphaValue = 1 } }
        clock += dt
        fireworks.strength = density.fireworks
        fireworks.update(dt)
        ambience.ground = ground
        ambience.update(dt, weather: weather, density: density, previous: previous)
        updateLitter(dt)
        for i in landed.indices where landed[i].active { updateLanded(i, dt) }
        if let end = countdownTo {
            let left = Int(ceil(end.timeIntervalSinceNow))
            if left <= 0 { countdownTo = nil; shown = -1; onZero?() }
            else if left <= 10 && left != shown { shown = left; fireworks.banner("\(left)", size: 120, y: ground.y + 230, hold: 0.45) }
        }
        let wind = sin(clock * 0.23) * 14 + sin(clock * 0.61) * 7
        let wanted = Int(Double(density.count) * weather.amount)
        let gust = 0.75 + 0.35 * sin(clock * 0.7) + 0.2 * sin(clock * 1.9)

        for i in particles.indices {
            if !particles[i].active {
                if i < wanted { spawn(i, scattered: true) }
                continue
            }
            let kind = particles[i].kind, z = particles[i].depth
            let n = particles[i].node
            var pos = n.position
            let oldX = Double(pos.x), oldY = Double(pos.y)
            if kind == .spring {
                let ph = particles[i].phase, side = sin(clock * 0.8 + ph) * 16 + wind * 0.8
                pos.x += (particles[i].vx + side) * dt
                pos.y += (sin(clock * 0.55 + ph * 2) * 15 + 3) * dt // thermals carry them up again
                if particles[i].tumble != nil { particles[i].tumble!.advance(dt); Flake3D.orient(n, particles[i].tumble!.orientation) } else { n.zRotation = -side * 0.014 }
            } else if kind == .wind || kind == .blossom {
                let leaf = kind == .wind, ph = particles[i].phase
                pos.x += (particles[i].vx * (leaf ? gust : 1) + (leaf ? 0 : wind) + sin(clock * 1.3 + ph) * (leaf ? 26 : 20)) * dt
                pos.y += sin(clock * (leaf ? 1.7 : 1.1) + ph * 2) * (leaf ? 30 : 13) * dt // rises and dips on the wind
                particles[i].tumble?.advance(dt)
                if let t = particles[i].tumble { Flake3D.orient(n, t.orientation) }
            } else if kind == .snow {
                pos.x += (wind * (0.4 + z) + sin(clock * (0.7 + z * 0.6) + particles[i].phase) * (9 + 10 * z)) * dt
                if particles[i].tumble != nil {
                    particles[i].tumble!.advance(dt)
                    Flake3D.orient(n, particles[i].tumble!.orientation)
                }
            } else {
                pos.x += particles[i].vx * dt
            }
            pos.y += particles[i].vy * dt
            n.position = pos

            let x = Double(pos.x), y = Double(pos.y)
            var gone = y < -20 || ((kind == .wind || kind == .spring) && x > Double(size.width) + 30)
            if kind == .rain, z > 0.3, let u = umbrellas.first(where: { abs(x - $0.x) < $0.half }) {
                let k = (x - u.x) / u.half
                let top = u.y - k * k * 13
                if y < top && oldY >= top { gone = true; splash(at: x, top + 1, scale: 0.7) }
            }
            // Snow lands on top of the snow that is already there
            let drift = dt > 0 ? (x - oldX) / dt : 0, radius = kind == .snow ? Double(n.size.height) * 0.3 : 0
            func surface(_ base: Double, _ id: Int?) -> Double { kind == .snow && y < base + 60 ? base + snowDepth(id, x) + radius : base }
            let floor = ground.isDock ? surface(ground.y, nil) : 0
            if !gone, ground.isDock, x > ground.minX + 6, x < ground.maxX - 6, y < floor, oldY >= min(floor, ground.y) {
                gone = true
                if kind == .rain { splash(at: x, ground.y + 1, scale: 1) }
                if kind == .wind || kind == .blossom || (kind == .spring && particles[i].tumble != nil) { settle(particles[i], at: x) }
                if kind == .snow { land(particles[i], at: x, drift: drift) }
                onHit?(kind, x)
            }
            // Only the nearer particles land on windows, the rest keep falling in front of them.
            // Edges right below the menu bar are skipped, or the whole screen would look empty.
            if !gone, z > 0.62 {
                for l in ledges where y < surface(l.y, l.id) && oldY >= l.y && l.y < Double(size.height) - 60 && l.spans.contains(where: { $0.contains(x) }) {
                    gone = true
                    if kind == .rain { splash(at: x, l.y + 1, scale: 0.8) }
                    if kind == .wind || kind == .blossom || (kind == .spring && particles[i].tumble != nil) { settle(particles[i], at: x, on: l) }
                    if kind == .snow { land(particles[i], at: x, on: l, drift: drift) }
                    onLedge?(kind, l.id, x)
                    break
                }
            }
            if gone {
                if i < wanted { spawn(i, scattered: false) } else {
                    particles[i].active = false
                    n.isHidden = true
                }
            }
        }

        for i in splashes.indices where splashes[i].life > 0 {
            splashes[i].life -= dt
            splashes[i].vy -= splashes[i].gravity * dt
            let n = splashes[i].node
            n.position.x += splashes[i].vx * dt
            n.position.y += splashes[i].vy * dt
            n.alpha = max(0, splashes[i].life / splashes[i].span) * density.alpha
            if splashes[i].life <= 0 { n.isHidden = true }
        }
    }
}
