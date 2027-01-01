import AppKit

/// Snow and rainwater along the top of the Dock or a window: a one-dimensional height field
final class DockSurface {
    let layer = CALayer()
    private let snowShade = CAShapeLayer(), snow = CAGradientLayer(), snowMask = CAShapeLayer(), water = CAShapeLayer(), glint = CAShapeLayer()
    private let step = 5.0
    /// How high each column can pile up, so the snow undulates naturally
    private var cap: [Double] = []
    /// Multiplies `cap`. The snow then slowly grows or settles towards the new height.
    var depth = 1.0
    /// Freshly cleared stretches stay thin for a while (1 = just cleared)
    private var cleared: [Double] = []
    private var level: Double? // where the slow change currently is
    private var h: [Double] = [], u: [Double] = [], v: [Double] = [], drip: [Double] = []
    private var wet = 0.0
    private var ground = Ground(minX: 0, maxX: 0, y: 0, isDock: false)
    private var redraw = 0.0

    /// Tongues of snow and icicles running down the front of the Dock, each with its own width, length and speed
    private struct Drip { var x: Double, half: Double, full: Double, rate: Double, skew: Double, ice: Bool, len = 0.0 }
    private var drips: [Drip] = []
    private let ice = CAShapeLayer()
    private let flashes = (0..<4).map { _ in CAGradientLayer() }
    private var nextFlash = 0
    private static let dripMax = 20.0, boxHeight = dripMax + 60

    private struct Bead { let layer: CAGradientLayer; var x = 0.0, y = 0.0, speed = 0.0, wait = 0.0, on = false }
    private var beads: [Bead] = []

    private let corner: Double, dripScale: Double
    private let meadow: Meadow
    /// On the Dock it goes behind the characters, in a layer of its own
    let grove: Grove
    var trees = Trees.few, cursor: CGPoint?
    /// Free height above the edge
    var room = Double.infinity

    init(corner: Double = 26, drips: Double = 1) {
        self.corner = corner; dripScale = drips; meadow = Meadow(size: mix(0.72, 1, drips)); grove = Grove(small: drips < 1)
        layer.addSublayer(grove.layer)
        snowShade.fillColor = CGColor(red: 0.66, green: 0.77, blue: 0.91, alpha: 0.85)
        snow.colors = [CGColor(red: 1, green: 1, blue: 1, alpha: 0.98), CGColor(red: 0.95, green: 0.975, blue: 1, alpha: 0.96),
                       CGColor(red: 0.74, green: 0.84, blue: 0.95, alpha: 0.92)]
        snow.locations = [0, NSNumber(value: 1 - (Self.dripMax + 6.7) / Self.boxHeight), 1]
        snow.startPoint = CGPoint(x: 0.5, y: 1); snow.endPoint = CGPoint(x: 0.5, y: 0)
        snow.mask = snowMask
        for f in flashes { f.type = .radial; f.startPoint = CGPoint(x: 0.5, y: 0.5); f.endPoint = CGPoint(x: 1, y: 1); f.opacity = 0; snow.addSublayer(f) }
        water.fillColor = CGColor(red: 0.6, green: 0.76, blue: 0.93, alpha: 0.5)
        glint.fillColor = nil
        glint.strokeColor = CGColor(red: 0.95, green: 0.98, blue: 1, alpha: 0.75)
        glint.lineWidth = 0.8
        ice.fillColor = CGColor(red: 0.8, green: 0.91, blue: 1, alpha: 0.72)
        ice.strokeColor = CGColor(red: 1, green: 1, blue: 1, alpha: 0.55)
        ice.lineWidth = 0.6
        for l in [water, glint, ice, snowShade, snow] { layer.addSublayer(l) }
        layer.addSublayer(meadow.layer)
        for _ in 0..<16 {
            let b = CAGradientLayer()
            b.colors = [CGColor(red: 0.85, green: 0.93, blue: 1, alpha: 0.05), CGColor(red: 0.88, green: 0.95, blue: 1, alpha: 0.8)]
            b.startPoint = CGPoint(x: 0.5, y: 1); b.endPoint = CGPoint(x: 0.5, y: 0)
            b.cornerRadius = 1.5
            b.isHidden = true
            layer.addSublayer(b)
            beads.append(Bead(layer: b, wait: .random(in: 0...4)))
        }
    }

    func setScale(_ s: Double) { grove.setScale(s); for l in layer.sublayers ?? [] { l.contentsScale = s } }

    /// Loses part of the snow at once
    func shake(_ share: Double) {
        meadow.ruffle(share * 14); grove.ruffle(share * 3)
        for i in h.indices { h[i] *= 1 - share }
        for i in drips.indices { drips[i].len *= 1 - share }
    }

    func setGround(_ g: Ground) {
        guard g != ground else { return }
        let n = max(Int((g.maxX - g.minX) / step), 2), shift = Int(((ground.minX - g.minX) / step).rounded())
        let small = g.isDock == ground.isDock && g.y == ground.y && h.count > 40 && abs(n - h.count) < 40 && abs(shift) < 40
        ground = g
        if small {
            // An icon came or went: keep the snow where it is and only extend or trim the ends
            func fit(_ a: [Double]) -> [Double] { (0..<n).map { a[min(max($0 - shift, 0), a.count - 1)] } }
            cleared = fit(cleared); h = fit(h); u = fit(u); v = fit(v); cap = fit(cap); drip = fit(drip)
            drips.removeAll { $0.x < g.minX + 28 || $0.x > g.maxX - 28 }
        } else if n != h.count {
            h = (0..<n).map { h.isEmpty ? 0 : h[min($0 * h.count / n, h.count - 1)] }
            u = Array(repeating: 0, count: n); v = u; cleared = u
            let ph = (0..<6).map { _ in Double.random(in: 0...(2 * .pi)) }
            cap = (0..<n).map { i in
                let x = Double(i)
                return max(1.8, 4.4 + 1.6 * sin(x * 0.071 + ph[0]) + 1.0 * sin(x * 0.19 + ph[1]) + 0.5 * sin(x * 0.53 + ph[2]))
            }
            // Small mounds here and there: uneven spacing, each with its own size and a gentler side
            var at = Double.random(in: 40...150)
            while at < g.maxX - g.minX - 40 {
                let tall = 2.5 + 5 * pow(Double.random(in: 0...1), 1.4), left = Double.random(in: 11...30), right = left * .random(in: 0.6...1.7)
                for i in 0..<n {
                    let d = (Double(i) + 0.5) * step - at
                    cap[i] += tall * exp(-pow(d / (d < 0 ? left : right), 2))
                }
                at += .random(in: 60...230)
            }
            drips.removeAll()
            var x = g.minX + 28 + .random(in: 0...20)
            while x < g.maxX - 28 {
                let ice = Double.random(in: 0...1) < 0.24
                let half: Double = ice ? .random(in: 1.8...3) : .random(in: 3.5...10)
                let full: Double = ice ? .random(in: 6...17) : 2.5 + 16 * pow(.random(in: 0...1), 1.9)
                drips.append(Drip(x: x, half: half, full: full * dripScale, rate: .random(in: 0.06...0.35), skew: .random(in: -0.35...0.35), ice: ice))
                x += half + .random(in: 5...46) // dense in places, bare in others
            }
            drip = (0..<n).map { i in
                let x = Double(i)
                return max(0.05, 0.5 + 0.35 * sin(x * 0.17 + ph[3]) + 0.25 * sin(x * 0.61 + ph[4]))
            }
        }
    }

    private func index(_ x: Double) -> Int? {
        let i = Int((x - ground.minX) / step)
        return h.indices.contains(i) ? i : nil
    }

    func hit(_ kind: Weather, x: Double) {
        if kind == .spring { return meadow.nourish(x, 9) } // a seed
        guard let i = index(x) else { return }
        if kind == .rain { v[i] -= 22 } else if kind == .snow { deposit(i, 0.55) }
    }

    private func deposit(_ i: Int, _ amount: Double) {
        for k in -3...3 where h.indices.contains(i + k) {
            let full = cap[i + k] * (level ?? depth)
            h[i + k] += amount * (1 - 0.94 * cleared[i + k]) * full / 5 * exp(-Double(k * k) / 3) * max(0, 1 - h[i + k] / full)
        }
    }

    /// Firework light reflected on the snow
    func flash(x: Double, color: CGColor) {
        let f = flashes[nextFlash]
        nextFlash = (nextFlash + 1) % flashes.count
        f.colors = [color.copy(alpha: 0.45)!, color.copy(alpha: 0)!]
        f.frame = CGRect(x: x - ground.minX - 260, y: -60, width: 520, height: 160)
        let a = CAKeyframeAnimation(keyPath: "opacity")
        a.values = [0, 1, 0]; a.keyTimes = [0, 0.1, 1]; a.duration = 1.3
        f.add(a, forKey: "flash")
    }

    func snowHeight(at x: Double) -> Double {
        guard let i = index(x) else { return 0 }
        let r = max(0, i - 2)...min(h.count - 1, i + 2)
        return r.reduce(0) { $0 + h[$1] } / Double(r.count)
    }

    /// How full the snow is compared with the chosen depth, 0...1
    var fullness: Double { h.isEmpty ? 0 : zip(h, cap).reduce(0) { $0 + min(1, $1.0 / ($1.1 * (level ?? depth))) } / Double(h.count) }

    /// A shovel passes over this spot
    func sweep(x: Double) {
        guard let i = index(x) else { return }
        for k in -2...2 where h.indices.contains(i + k) { h[i + k] = min(h[i + k], 0.7 + abs(Double(k)) * 0.25); cleared[i + k] = 1 }
    }

    func water(x: Double) { meadow.nourish(x, 42) }

    /// Footprints left by the characters
    func press(x: Double) {
        meadow.brush(x)
        guard let i = index(x) else { return }
        for k in -1...1 where h.indices.contains(i + k) { h[i + k] *= k == 0 ? 0.72 : 0.86 }
    }

    func update(dt: Double, weather: Weather, density: Density) {
        guard h.count > 2 else { return }
        layer.isHidden = !ground.isDock
        let n = h.count, now = level ?? depth
        level = now + max(-0.015 * dt, min(0.015 * dt, depth - now)) // about 100 s from Medium to Deep
        if weather == .snow {
            // Slow base accumulation, with landing flakes added on top
            for _ in 0..<2 { deposit(.random(in: 0..<n), 0.35 * dt * 60 * Double(density.count) / 90 * 0.25) }
        } else {
            let melt = weather.isWet ? 0.9 : weather == .spring ? 1.1 : weather == .sunny ? 0.6 : 0.3
            for i in 0..<n { h[i] = max(0, h[i] - melt * dt) }
        }
        for i in 0..<n where h[i] > cap[i] * level! { h[i] -= (h[i] - cap[i] * level!) * min(1, 0.3 * dt) }
        for i in 0..<n { cleared[i] = max(0, cleared[i] - dt / 150) }
        let old = h
        // Smooth how full each column is rather than its height, so mounds keep their shape
        for i in 1..<(n - 1) { h[i] += (old[i - 1] / cap[i - 1] + old[i + 1] / cap[i + 1] - 2 * old[i] / cap[i]) * cap[i] * min(0.4, 0.2 * dt) * (1 - 0.9 * cleared[i]) }

        for i in drips.indices {
            let local = snowHeight(at: drips[i].x)
            let want = drips[i].full * min(1, max(0, (local - 0.8) / 3.2))
            let step = (want > drips[i].len ? drips[i].rate : 0.8) * dt
            drips[i].len += max(-step, min(step, want - drips[i].len))
        }

        wet += ((weather.isWet ? 1 : 0) - wet) * min(1, dt * 0.6)
        if wet > 0.01 {
            let ou = u
            for i in 0..<n {
                let l = ou[max(i - 1, 0)], r = ou[min(i + 1, n - 1)]
                v[i] += ((l + r - 2 * ou[i]) * 260 - ou[i] * 40) * dt
                v[i] *= exp(-2.6 * dt)
            }
            for i in 0..<n { u[i] = min(max(u[i] + v[i] * dt, -1.6), 3) }
        }
        updateBeads(dt, raining: weather.isWet)
        meadow.update(dt, active: weather == .spring && ground.isDock, ground: ground, snow: { self.snowHeight(at: $0) }, edge: drop)
        grove.update(dt, active: ground.isDock && room > 90, weather: weather, amount: trees, ground: ground, cursor: cursor, snow: { self.snowHeight(at: $0) }, edge: drop)

        redraw += dt
        if wet > 0.01 || redraw > 0.12 { redraw = 0; rebuild() }
    }

    private func updateBeads(_ dt: Double, raining: Bool) {
        for i in beads.indices {
            if !beads[i].on {
                beads[i].wait -= dt
                if raining, beads[i].wait <= 0, ground.maxX - ground.minX > 80 {
                    beads[i].on = true
                    beads[i].x = .random(in: (ground.minX + 26)...(ground.maxX - 26))
                    beads[i].y = 0
                    beads[i].speed = .random(in: 4...12)
                    beads[i].layer.isHidden = false
                }
                continue
            }
            // Beads of water slide down in fits and starts
            if Double.random(in: 0...1) < dt * 1.5 { beads[i].speed = .random(in: 2...60) }
            beads[i].y += beads[i].speed * dt
            let len = 4 + beads[i].speed * 0.2
            let b = beads[i].layer
            b.frame = CGRect(x: beads[i].x, y: ground.y - beads[i].y - len, width: 3, height: len)
            b.opacity = Float(min(1, max(0, (ground.y - 14 - beads[i].y) / 25)) * 0.8)
            if beads[i].y > ground.y - 14 {
                beads[i].on = false
                beads[i].wait = .random(in: 0.5...4)
                b.isHidden = true
            }
        }
    }

    /// Both ends follow the Dock's rounded corners
    private func drop(_ px: Double) -> Double {
        let r = corner, d = min(px - ground.minX, ground.maxX - px)
        guard d < r else { return 0 }
        let k = 1 - max(0, d) / r
        return r * (1 - sqrt(max(0, 1 - k * k)))
    }

    private func rebuild() {
        let n = h.count
        func x(_ i: Int) -> Double { ground.minX + (Double(i) + 0.5) * step }
        func edge(_ i: Int) -> Double { drop(x(i)) }
        let i0 = min(1, n - 1), i1 = max(n - 2, 0)
        guard i1 > i0 else { return }
        func smooth(_ path: CGMutablePath, _ pts: [CGPoint], start: Bool) {
            if start { path.move(to: pts[0]) } else { path.addLine(to: pts[0]) }
            for i in 1..<pts.count {
                let m = CGPoint(x: (pts[i - 1].x + pts[i].x) / 2, y: (pts[i - 1].y + pts[i].y) / 2)
                path.addQuadCurve(to: m, control: pts[i - 1])
            }
            path.addLine(to: pts.last!)
        }

        let mean = h.reduce(0, +) / Double(n)
        let visible = mean > 0.15
        snow.isHidden = !visible; ice.isHidden = !visible; snowShade.isHidden = !visible
        if visible {
            func shape(_ low: Double) -> CGPath {
                // Sample the lower edge every 2 pt so the snow tongues look round
                var bottom: [CGPoint] = []
                // Snow drapes over the rounded corners and thins out where they get steep
                let left = ground.minX + 3, right = ground.maxX - 3
                var top: [CGPoint] = []
                var tx = left
                while tx < right {
                    let f = (tx - ground.minX) / step - 0.5, i = min(max(Int(f), 0), n - 2), k = min(max(f - Double(i), 0), 1)
                    let taper = sqrt(min(1, min(tx - left, right - tx) / 25))
                    top.append(CGPoint(x: tx, y: ground.y - drop(tx) + mix(h[i], h[i + 1], k) * taper))
                    tx += min(tx - left, right - tx) < 30 ? 1.5 : step
                }
                top.append(CGPoint(x: right, y: ground.y - drop(right)))
                var px = right
                while px > left {
                    let f = (px - ground.minX) / step - 0.5, i = min(max(Int(f), 0), n - 2), k = min(max(f - Double(i), 0), 1)
                    let taper = sqrt(min(1, min(px - left, right - px) / 25))
                    let sag = mix(h[i] * drip[i], h[i + 1] * drip[i + 1], k) * 0.45
                    var y = 7 * (1 - exp(-sag / 7)) // deep snow piles up rather than hanging down
                    for d in drips where !d.ice && abs(px - d.x) < d.half * 2.2 && d.len > 0.05 {
                        let u = (px - d.x) / d.half, a = abs(u + d.skew * u * u * 0.5)
                        y += d.len * exp(-1.1 * a * a * a)
                    }
                    bottom.append(CGPoint(x: px, y: ground.y - drop(px) - (y + low) * taper))
                    px -= 2
                }
                bottom.append(CGPoint(x: left, y: ground.y - drop(left)))
                let p = CGMutablePath()
                smooth(p, top, start: true); smooth(p, bottom, start: false)
                p.closeSubpath()
                return p
            }
            let box = CGRect(x: ground.minX, y: ground.y - Self.dripMax - 6, width: ground.maxX - ground.minX, height: Self.boxHeight)
            snow.frame = box
            var shift = CGAffineTransform(translationX: -box.minX, y: -box.minY)
            snowMask.path = shape(0).copy(using: &shift)
            let q = CGMutablePath()
            for d in drips where d.ice && d.len > 0.5 { // Icicles: wide at the top, pointed at the bottom, slightly bent
                let top = ground.y + 0.5, tip = CGPoint(x: d.x + d.skew * 3, y: ground.y - d.len - 1)
                q.move(to: CGPoint(x: d.x - d.half, y: top))
                q.addQuadCurve(to: tip, control: CGPoint(x: d.x - d.half * 0.35, y: ground.y - d.len * 0.45))
                q.addQuadCurve(to: CGPoint(x: d.x + d.half, y: top), control: CGPoint(x: d.x + d.half * 0.35, y: ground.y - d.len * 0.45))
                q.closeSubpath()
            }
            ice.path = q
            snowShade.path = shape(min(1, mean * 0.3))
        }

        water.isHidden = wet < 0.02; glint.isHidden = water.isHidden
        if wet >= 0.02 {
            let top = (i0...i1).map { CGPoint(x: x($0), y: ground.y - edge($0) + (1.6 + u[$0]) * wet) }
            let bottom = (i0...i1).reversed().map { CGPoint(x: x($0), y: ground.y - edge($0) - 1.8 * wet) }
            let p = CGMutablePath()
            smooth(p, top, start: true); smooth(p, Array(bottom), start: false)
            p.closeSubpath()
            water.path = p
            let g = CGMutablePath()
            smooth(g, top, start: true)
            glint.path = g
            glint.opacity = Float(wet)
        }
    }
}
