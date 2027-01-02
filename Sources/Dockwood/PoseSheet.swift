import AppKit
import simd
import SpriteKit

enum PoseSheet {
    static func writeSnow(to path: String) {
        let c = CGContext(data: nil, width: 1400, height: 480, bitsPerComponent: 8, bytesPerRow: 0,
                          space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.scaleBy(x: 2, y: 2)
        c.setFillColor(CGColor(red: 0.08, green: 0.1, blue: 0.15, alpha: 1)); c.fill(CGRect(x: 0, y: 120, width: 700, height: 120))
        c.setFillColor(CGColor(red: 0.95, green: 0.95, blue: 0.96, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: 700, height: 120))
        for row in 0...1 {
            let y = Double(row) * 120
            for i in 0..<Snowflake.styles { // enlarged on the left for detail, actual size on the right
                for (x, d) in [(20 + Double(i) * 62, 52.0), (420 + Double(i) * 44, 10 + Double(i) * 2.4)] {
                    c.saveGState(); c.translateBy(x: x, y: y + 58); Snowflake.draw(i, in: c, size: d); c.restoreGState()
                }
            }
            let s = DockSurface()
            s.setGround(Ground(minX: 20, maxX: 680, y: y + 25, isDock: true))
            for _ in 0..<(60 * 240) { s.update(dt: 1 / 60, weather: .snow, density: .light) }
            s.layer.render(in: c)
        }
        let rep = NSBitmapImageRep(cgImage: c.makeImage()!)
        try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
    }

    /// Crystals at many angles and sizes, then the depth settings: each is reached from the previous one, with the seconds waited listed below
    static func writeFlakes(to path: String) {
        let w = 1000.0, view = SKView(frame: NSRect(x: 0, y: 0, width: w, height: 300)), scene = WeatherScene(size: CGSize(width: w, height: 300))
        view.presentScene(scene)
        scene.removeAllChildren()
        for (k, c) in [NSColor(srgbRed: 0.12, green: 0.2, blue: 0.14, alpha: 1), NSColor(srgbRed: 0.95, green: 0.95, blue: 0.96, alpha: 1)].enumerated() {
            let b = SKSpriteNode(color: c, size: CGSize(width: w, height: 150)); b.position = CGPoint(x: w / 2, y: 75 + 150 * Double(1 - k)); b.zPosition = -1; scene.addChild(b)
            for i in 0..<26 {
                let d = i < 10 ? 84.0 : 8 + Double(i - 10) * 1.6, n = SKSpriteNode(texture: (d < 15 ? scene.smallFlakeTex : scene.flakeTex)[i % 6], size: CGSize(width: d, height: d))
                n.position = CGPoint(x: i < 10 ? 50 + Double(i) * 98 : 40 + Double(i - 10) * 60, y: 150 * Double(1 - k) + (i < 10 ? 95 : 26))
                n.shader = Flake3D.shader
                let tilt = i < 10 ? Float(i) * 0.17 : .random(in: 0...3)
                Flake3D.orient(n, simd_quatf(angle: tilt, axis: simd_normalize([cos(Float(i)), sin(Float(i)), 0])) * simd_quatf(angle: Float(i), axis: [0, 0, 1]))
                scene.addChild(n)
            }
        }
        let air = WeatherScene(size: CGSize(width: w, height: 800)), airView = SKView(frame: NSRect(x: 0, y: 0, width: w, height: 800))
        air.weather = .snow; air.density = .medium
        airView.presentScene(air)
        for k in 0..<1200 { air.update(1 + Double(k) / 30) }
        air.backgroundColor = NSColor(srgbRed: 0.14, green: 0.24, blue: 0.2, alpha: 1)
        let sky = airView.texture(from: air, crop: CGRect(x: 0, y: 0, width: w, height: 800))!.cgImage()
        try! NSBitmapImageRep(cgImage: sky).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path + ".sky.png"))
        let flakes = view.texture(from: scene, crop: CGRect(x: 0, y: 0, width: w, height: 300))!.cgImage()
        let c = CGContext(data: nil, width: 2000, height: 1560, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.setFillColor(CGColor(red: 0.14, green: 0.24, blue: 0.14, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: 2000, height: 1560))
        c.draw(flakes, in: CGRect(x: 0, y: 960, width: 2000, height: 600))
        c.scaleBy(x: 2, y: 2)
        let s = DockSurface(); s.setGround(Ground(minX: 20, maxX: 980, y: 40, isDock: true))
        var row = 0.0
        func run(_ sec: Int) { for _ in 0..<(sec * 60) { s.update(dt: 1 / 60, weather: .snow, density: .medium) } }
        for (d, waits) in [(1.0, [150]), (2.5, [20, 40, 90]), (0.55, [60, 120])] {
            s.depth = d
            for t in waits { run(t); c.saveGState(); c.translateBy(x: 0, y: 400 - row * 80); s.layer.render(in: c); c.restoreGState(); row += 1 }
        }
        try! NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
    }

    /// Pet sheet: one full cycle each of walk, trot and gallop, plus transitions such as sitting and lying down; also checks planted paws for slipping
    static func writePets(to path: String) {
        let k = 1.9, w = PetRenderer.size.width * k, h = PetRenderer.size.height * k, cols = 8
        let c = CGContext(data: nil, width: Int(w) * cols, height: Int(h) * 10, bitsPerComponent: 8, bytesPerRow: 0,
                          space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        var row = 0
        func cell(_ p: Pet, _ r: PetRenderer, _ i: Int) {
            let q = CGRect(x: Double(i) * floor(w), y: Double(9 - row) * floor(h), width: w, height: h)
            c.setFillColor((i + row) % 2 == 0 ? CGColor(red: 0.84, green: 0.88, blue: 0.93, alpha: 1) : CGColor(red: 0.2, green: 0.26, blue: 0.36, alpha: 1))
            c.fill(q)
            if let m = r.render(p) { c.draw(m, in: q) }
        }
        for kind in PetKind.allCases {
            let r = PetRenderer(pixelsPerUnit: k, kind: kind)
            for speed in [16.0, 40, 118] {
                let p = Pet(kind); p.minX = -9000; p.maxX = 9000; p.place(at: 0)
                var ox = 38.0
                func tick() { ox += speed / 120; p.update(dt: 1 / 120, owner: ox, ownerDir: 1, ownerSpeed: speed, close: false) }
                for _ in 0..<480 { tick() }
                var slip = 0.0, n = 0
                for _ in 0..<480 {
                    let a = (0..<4).map { (p.planted($0), p.x + p.paw($0).at.x) }
                    tick()
                    for i in 0..<4 where a[i].0 && p.planted(i) { slip += abs(p.x + p.paw(i).at.x - a[i].1); n += 1 }
                }
                print(kind.rawValue, "speed", Int(p.vx), String(format: "planted-paw slip %.1f%% of body travel", slip / Double(max(n, 1)) / (abs(p.vx) / 120) * 100))
                let each = p.stride / abs(p.vx) / Double(cols)
                for i in 0..<cols { cell(p, r, i); for _ in 0..<max(1, Int((each * 120).rounded())) { tick() } }
                row += 1
            }
            for acts in [[(Pet.Action.sit, 0.14), (.sit, 0.3), (.sit, 1), (.nap, 0.6), (.nap, 0.9), (.nap, 3), (.stretch, 0.4), (.stretch, 1.2)],
                         [(.lick, 0.8), (.lick, 1.8), (.happy, 1), (.spin, 0.4), (.spin, 0.8), (.hop, 0.18), (.hop, 0.36), (.hop, 0.62)]] {
                for (i, a) in acts.enumerated() {
                    let p = Pet(kind); p.minX = -9000; p.maxX = 9000; p.controlled = true; p.faceTo = 100
                    for _ in 0..<120 { p.update(dt: 1 / 120, owner: 60, ownerDir: 0, ownerSpeed: 0, close: false) }
                    p.perform(a.0)
                    for _ in 0..<Int(a.1 * 120) { p.update(dt: 1 / 120, owner: 60, ownerDir: 0, ownerSpeed: 0, close: false) }
                    cell(p, r, i)
                }
                row += 1
            }
        }
        let rep = NSBitmapImageRep(cgImage: c.makeImage()!)
        try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
    }

    static func writeFireworks(to path: String) {
        let size = CGSize(width: 1710, height: 1112), w = 855.0, h = 556.0
        let view = SKView(frame: CGRect(origin: .zero, size: size)), scene = WeatherScene(size: size)
        view.allowsTransparency = true
        scene.ground = Ground(minX: 126, maxX: 1582, y: 88, isDock: true)
        scene.weather = .snow
        scene.density = .medium
        view.presentScene(scene)
        let c = CGContext(data: nil, width: Int(w * 2), height: Int(h * 2), bitsPerComponent: 8, bytesPerRow: 0,
                          space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        var zero = false, flashes = 0
        scene.onZero = { zero = true; scene.fireworks.banner("Happy New Year 2027", size: 76, y: 328, hold: 6); scene.fireworks.show(seconds: 45, gap: 0.95, from: 240...1470, base: 92) }
        scene.fireworks.onFlash = { _, _ in flashes += 1 }
        scene.countdownTo = Date().addingTimeInterval(2.6)
        for (i, wait) in [1.0, 4.4, 1.0, 1.0].enumerated() { // advance in real time, just like the running app
            let until = Date().addingTimeInterval(wait)
            while Date() < until { RunLoop.main.run(until: Date().addingTimeInterval(0.016)); scene.update(CACurrentMediaTime()) }
            let r = CGRect(x: Double(i % 2) * w, y: Double(1 - i / 2) * h, width: w, height: h)
            c.setFillColor(i == 3 ? CGColor(red: 0.93, green: 0.94, blue: 0.96, alpha: 1) : CGColor(red: 0.12, green: 0.15, blue: 0.24, alpha: 1)); c.fill(r)
            if let t = view.texture(from: scene, crop: CGRect(origin: .zero, size: size)) { c.draw(t.cgImage(), in: r) }
        }
        print("countdown reached zero:", zero, "bursts:", flashes)
        let rep = NSBitmapImageRep(cgImage: c.makeImage()!)
        try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
    }

    /// Every weather with the characters underneath, on dark and light backgrounds
    static func writeWeathers(to path: String) {
        let size = CGSize(width: 1200, height: 700), list: [Weather] = [.storm, .wind, .blossom, .fog, .sunny, .starry]
        let c = CGContext(data: nil, width: 2400, height: 2100, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let g = Ground(minX: 100, maxX: 1100, y: 70, isDock: true)
        for (i, w) in list.enumerated() {
            let view = SKView(frame: CGRect(origin: .zero, size: size)), scene = WeatherScene(size: size), s = DockSurface(), d = Director(scale: 1)
            view.allowsTransparency = true
            scene.ground = g; scene.density = .medium; scene.backgroundColor = .clear
            view.presentScene(scene)
            s.setGround(g); d.setGround(g)
            d.snowHeight = { s.snowHeight(at: $0) }; d.layer.addSublayer(s.layer); s.layer.zPosition = 10
            d.setCast(Species.residents); d.setPets(PetKind.allCases)
            scene.weather = w == .sunny ? .rain : .none; scene.weather = w; d.weather = w
            scene.onHit = { s.hit($0, x: $1) }
            var bolt = false
            scene.ambience.onThunder = { bolt = true; d.startle() }
            var k = 0
            while k < 900 || (w == .storm && !bolt && k < 2400) {
                scene.update(1 + Double(k) / 30); scene.umbrellas = d.umbrellas; d.update(dt: 1 / 30, cursor: nil); s.update(dt: 1 / 30, weather: w, density: .medium); k += 1
                if w == .storm, k < 900 { bolt = false }
            }
            for j in 1...4 where w == .storm { scene.update(1 + Double(k + j) / 30); d.update(dt: 1 / 30, cursor: nil) }
            let r = CGRect(x: Double(i % 2) * 1200, y: Double(2 - i / 2) * 700, width: 1200, height: 700)
            let day = w == .blossom || w == .sunny
            c.setFillColor(day ? CGColor(red: 0.56, green: 0.74, blue: 0.86, alpha: 1) : w == .wind ? CGColor(red: 0.93, green: 0.93, blue: 0.94, alpha: 1) : CGColor(red: 0.13, green: 0.17, blue: 0.27, alpha: 1)); c.fill(r)
            c.setFillColor(CGColor(gray: day ? 1 : 0.6, alpha: 0.25)); c.fill(CGRect(x: r.minX + 100, y: r.minY + 6, width: 1000, height: 64))
            if let t = view.texture(from: scene, crop: CGRect(origin: .zero, size: size)) { c.draw(t.cgImage(), in: r) }
            c.saveGState(); c.translateBy(x: r.minX, y: r.minY); d.layer.render(in: c); c.restoreGState()
        }
        try! NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
    }

    /// Pretend windows: piled up, overlapping, dragged quickly, one closed, and maximized below the menu bar
    static func writeLedges(to path: String) {
        let c = CGContext(data: nil, width: 2000, height: 2000, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.scaleBy(x: 2, y: 2)
        let l = WindowLedges(scale: 2)
        var list = [WindowFrame(id: 1, rect: CGRect(x: 380, y: 60, width: 420, height: 210)), WindowFrame(id: 2, rect: CGRect(x: 80, y: 90, width: 560, height: 230))]
        func run(_ secs: Double, _ w: Weather = .snow, move: (Double) -> Void = { _ in }) {
            for _ in 0..<Int(secs * 60) { move(1 / 60.0); l.update(dt: 1 / 60, windows: list, elapsed: 1 / 60, width: 1000, floor: 30, weather: w, density: .medium, depth: 0.8) }
        }
        func shot(_ row: Int, _ n: Int) {
            c.saveGState(); c.translateBy(x: Double(row % 2) * 500, y: Double(2 - row / 2) * 333); c.clip(to: CGRect(x: 0, y: 0, width: 496, height: 330)); c.scaleBy(x: 0.55, y: 0.55)
            c.setFillColor(CGColor(red: 0.3, green: 0.45, blue: 0.4, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: 1000, height: 700))
            for w in list.reversed() {
                c.setFillColor(w.id == 1 ? CGColor(red: 0.97, green: 0.97, blue: 0.98, alpha: 1) : CGColor(red: 0.18, green: 0.19, blue: 0.24, alpha: 1))
                c.addPath(CGPath(roundedRect: w.rect, cornerWidth: 14, cornerHeight: 14, transform: nil)); c.fillPath()
            }
            l.layer.render(in: c)
            c.restoreGState()
            print("shot", n, l.ledges.map { "\($0.id): \($0.spans)" })
        }
        run(90); shot(0, 0)
        func drag(_ v: Double) -> (Double) -> Void { { dt in list[0] = WindowFrame(id: 1, rect: list[0].rect.offsetBy(dx: v * dt * 0.4, dy: v * dt)) } }
        run(1, move: drag(130)); shot(1, 1)     // gentle drag
        run(0.25, move: drag(1100)); shot(2, 2) // quick drag
        list.remove(at: 1); run(0.25); shot(3, 3) // closed
        run(60, .rain); shot(4, 4)
        list = [WindowFrame(id: 3, rect: CGRect(x: 0, y: 40, width: 1000, height: 520))]; run(90); shot(5, 5)
        try! NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
    }

    /// One stretch of the Dock, photographed every 0.3 s while flakes land on it
    static func writeLanding(to path: String) {
        let size = CGSize(width: 460, height: 150), view = SKView(frame: CGRect(origin: .zero, size: size)), scene = WeatherScene(size: size), s = DockSurface()
        let g = Ground(minX: -30, maxX: 490, y: 40, isDock: true)
        view.allowsTransparency = true; view.presentScene(scene)
        scene.ground = g; scene.density = .heavy; scene.weather = .snow; scene.backgroundColor = .clear; s.setGround(g); s.depth = 1.7
        scene.snowDepth = { s.snowHeight(at: $1) }; scene.onHit = { s.hit($0, x: $1) }
        let c = CGContext(data: nil, width: 1840, height: 2400, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.scaleBy(x: 2, y: 2)
        var t = 1.0
        func run(_ secs: Double) { for _ in 0..<Int(secs * 30) { t += 1 / 30; scene.update(t); s.update(dt: 1 / 30, weather: .snow, density: .heavy) } }
        run(40)
        for i in 0..<16 {
            run(0.3)
            let r = CGRect(x: Double(i % 2) * 460, y: Double(7 - i / 2) * 150, width: 456, height: 147)
            c.saveGState(); c.clip(to: r); c.setFillColor(CGColor(red: 0.16, green: 0.24, blue: 0.3, alpha: 1)); c.fill(r)
            if let p = view.texture(from: scene, crop: CGRect(origin: .zero, size: size)) { c.draw(p.cgImage(), in: CGRect(origin: r.origin, size: size)) }
            c.translateBy(x: r.minX, y: r.minY); s.layer.render(in: c); c.restoreGState()
        }
        try! NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
    }

    /// Spring arriving after deep snow: the Dock and a window at several moments
    static func writeSpring(to path: String) {
        let size = CGSize(width: 900, height: 330), times = [0.0, 25, 20, 30, 45, 70, 0]
        let view = SKView(frame: CGRect(origin: .zero, size: size)), scene = WeatherScene(size: size), s = DockSurface(), d = Director(scale: 2), l = WindowLedges(scale: 2)
        let g = Ground(minX: 40, maxX: 860, y: 46, isDock: true), list = [WindowFrame(id: 1, rect: CGRect(x: 500, y: 90, width: 320, height: 110))]
        view.allowsTransparency = true; scene.ground = g; scene.density = .medium; view.presentScene(scene); scene.backgroundColor = .clear
        s.setGround(g); d.setGround(g); s.layer.zPosition = 10; l.layer.zPosition = 10; d.layer.addSublayer(s.layer); d.layer.addSublayer(l.layer)
        d.ceiling = size.height; d.snowHeight = { s.snowHeight(at: $0) }; d.ledgeSnow = { l.snowHeight(id: $0, x: $1) }; d.onStep = { s.press(x: $0) }
        d.onWater = { id, x in if let id { l.water(id: id, x: x) } else { s.water(x: x) } }
        scene.onHit = { s.hit($0, x: $1) }; scene.onLedge = { l.hit($0, id: $1, x: $2) }
        d.setCast([.elf, .frost, .bunny, .bear]); d.setPets(PetKind.allCases)
        var w = Weather.snow, t = 1.0
        func run(_ secs: Double) { for _ in 0..<Int(secs * 30) { t += 1 / 30; scene.weather = w; d.weather = w; s.update(dt: 1 / 30, weather: w, density: .medium); l.update(dt: 1 / 30, windows: list, elapsed: 1 / 30, width: 900, floor: 76, weather: w, density: .medium, depth: 0.8); scene.ledges = l.ledges; d.setLedges(l.ledges); scene.update(t); d.update(dt: 1 / 30, cursor: nil) } }
        run(70); w = .spring
        let c = CGContext(data: nil, width: 1800, height: 330 * 2 * times.count, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        for (i, wait) in times.enumerated() {
            if i == times.count - 1 { w = .none; run(6) } // and away again
            run(wait)
            c.saveGState(); c.translateBy(x: 0, y: Double(times.count - 1 - i) * 660); c.scaleBy(x: 2, y: 2); c.clip(to: CGRect(x: 0, y: 0, width: 900, height: 327))
            c.setFillColor(i % 2 == 0 ? CGColor(red: 0.62, green: 0.78, blue: 0.86, alpha: 1) : CGColor(red: 0.2, green: 0.27, blue: 0.3, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: 900, height: 330))
            c.setFillColor(CGColor(gray: 0.97, alpha: 1)); c.addPath(CGPath(roundedRect: list[0].rect, cornerWidth: 14, cornerHeight: 14, transform: nil)); c.fillPath()
            c.setFillColor(CGColor(gray: 1, alpha: 0.3)); c.addPath(CGPath(roundedRect: CGRect(x: 40, y: -30, width: 820, height: 76), cornerWidth: 26, cornerHeight: 26, transform: nil)); c.fillPath()
            if let m = view.texture(from: scene, crop: CGRect(origin: .zero, size: size)) { c.draw(m.cgImage(), in: CGRect(origin: .zero, size: size)) }
            d.layer.render(in: c); c.restoreGState()
        }
        try! NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
    }

    /// The same row of trees in every kind of weather, with a few characters for scale and a small window
    static func writeTrees(to path: String) {
        let w = 1456.0, h = 250.0, list: [Weather] = [.spring, .blossom, .sunny, .none, .wind, .fog, .rain, .starry, .snow]
        let c = CGContext(data: nil, width: Int(w), height: Int(h) * list.count, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let g = Ground(minX: 20, maxX: w - 420, y: 40, isDock: true), s = DockSurface(), d = Director(scale: 2), l = WindowLedges(scale: 2), win = [WindowFrame(id: 1, rect: CGRect(x: w - 385, y: 20, width: 365, height: 110))]
        s.setGround(g); d.setGround(g); d.visiting = false; d.workerVisits = false; d.setCast([.elf, .bunny, .penguin])
        d.snowHeight = { s.snowHeight(at: $0) }; s.layer.zPosition = 10; l.layer.zPosition = 10; s.grove.layer.zPosition = 0.5
        for x in [s.layer, l.layer, s.grove.layer] { d.layer.addSublayer(x) }
        var worst = 0.0, busy = 0.0, secs = 0.0, slow: [String] = []
        for (i, now) in list.enumerated() {
            d.weather = now
            let time = now == .snow ? 75.0 : 22
            for _ in 0..<Int(time * 30) {
                CATransaction.begin(); CATransaction.setDisableActions(true)
                let t = CFAbsoluteTimeGetCurrent(); s.update(dt: 1 / 30, weather: now, density: .light); let e = CFAbsoluteTimeGetCurrent() - t; worst = max(worst, e); busy += e; if e > 0.012 { slow.append(String(format: "\(now) %.0f ms", e * 1000)) }
                l.update(dt: 1 / 30, windows: win, elapsed: 1 / 30, width: w, floor: 70, weather: now, density: .light, depth: 0.8); d.update(dt: 1 / 30, cursor: nil)
                CATransaction.commit()
            }
            secs += time
            c.saveGState(); c.translateBy(x: 0, y: Double(list.count - 1 - i) * h); c.clip(to: CGRect(x: 0, y: 0, width: w, height: h - 3))
            c.setFillColor(rgb(now == .starry ? 0x26324F : now.isWet ? 0x8495A5 : now == .fog ? 0xB9C4C8 : now == .snow ? 0x7F9DB5 : i % 2 == 0 ? 0xBFDDEB : 0xE9EEF0)); c.fill(CGRect(x: 0, y: 0, width: w, height: h))
            c.setFillColor(rgb(0xFFFFFF, 0.35)); c.addPath(CGPath(roundedRect: CGRect(x: 20, y: -40, width: w - 440, height: 80), cornerWidth: 26, cornerHeight: 26, transform: nil)); c.fillPath()
            c.setFillColor(rgb(0xF8F8FA)); c.addPath(CGPath(roundedRect: win[0].rect, cornerWidth: 12, cornerHeight: 12, transform: nil)); c.fillPath()
            inOrder(s.grove.layer); inOrder(d.layer); d.layer.render(in: c); c.restoreGState()
        }
        for k in TreeKind.allCases {
            let a = CFAbsoluteTimeGetCurrent(), t = TreeArt(k, size: 1), b = CFAbsoluteTimeGetCurrent(); _ = t.wood(); let e = CFAbsoluteTimeGetCurrent(); _ = t.leaves(.sunny); let f = CFAbsoluteTimeGetCurrent(); _ = t.snow()
            print(k, [b - a, e - b, f - e, CFAbsoluteTimeGetCurrent() - f].map { String(format: "%.1f", $0 * 1000) }, "ms for branches, wood, leaves, snow")
        }
        print(String(format: "%d trees, %.1f ms/s on average, slowest frame %.0f ms", s.grove.count, busy / secs * 1000, worst * 1000), "slow frames:", slow)
        // Every kind up close
        let seasons: [Weather] = [.spring, .blossom, .sunny, .wind, .snow], q = CGContext(data: nil, width: 1900, height: 1900, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        q.setFillColor(rgb(0xA9C6D6)); q.fill(CGRect(x: 0, y: 0, width: 1900, height: 1900))
        for (i, k) in TreeKind.allCases.enumerated() {
            let t = TreeArt(k, size: 1)
            for (j, now) in seasons.enumerated() {
                let b = k.box, r = CGRect(x: Double(i) * 316 + 158 - b.width * 0.83, y: Double(seasons.count - 1 - j) * 380 + 20, width: b.width * 1.66, height: b.height * 1.66), v = t.leaves(now)
                if let v { q.draw(v.back, in: r) }; q.draw(t.wood(), in: r); if let v { q.draw(v.front, in: r) }; if now == .snow { q.draw(t.snow(), in: r) }
            }
        }
        try! NSBitmapImageRep(cgImage: q.makeImage()!).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path + ".kinds.png"))
        try! NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
    }

    /// Weather moves and mishaps frame by frame, then everybody's clothes for each kind of weather
    static func writeMoves(to path: String) {
        let k = 1.0, w = ElfRenderer.size.width * k, h = ElfRenderer.size.height * k, cols = 14
        typealias Row = (Species, Weather, Elf.Action, Double)
        let list: [Row] = [(.elf, .rain, .slip, 0.28), (.fox, .snow, .slip, 0.28), (.bear, .fog, .trip, 0.26), (.frost, .rain, .stomp, 0.14), (.deer, .storm, .wobble, 0.15), (.elf, .none, .dust, 0.18),
                           (.mushroom, .snow, .shiver, 0.22), (.bunny, .blossom, .sneeze, 0.18), (.elf, .wind, .brace, 0.28), (.fox, .sunny, .wipe, 0.15), (.frost, .sunny, .fan, 0.2), (.elf, .starry, .point, 0.22),
                           (.frost, .starry, .yawn, 0.16), (.bear, .none, .pant, 0.2), (.elf, .none, .think, 0.25), (.deer, .fog, .peek, 0.2), (.penguin, .rain, .slip, 0.28), (.dragon, .snow, .shiver, 0.22),
                           (.elf, .spring, .water, 0.27), (.bunny, .spring, .sniff, 0.2), (.frost, .spring, .blow, 0.22)]
        let c = CGContext(data: nil, width: Int(w) * cols, height: Int(h) * list.count, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        for (row, (sp, weather, what, each)) in list.enumerated() {
            let e = Elf(sp), r = ElfRenderer(pixelsPerUnit: k, species: sp)
            e.controlled = true; e.weather = weather; e.minX = -5000; e.maxX = 5000; e.place(at: 0)
            for _ in 0..<240 { e.update(dt: 1 / 120) }
            if [.slip, .trip, .wobble].contains(what) { e.perform(.run); e.goal = 4000; for _ in 0..<120 { e.update(dt: 1 / 120) } }
            e.perform(what)
            for i in 0..<cols {
                let q = CGRect(x: Double(i) * w, y: Double(list.count - 1 - row) * h, width: w, height: h)
                c.setFillColor((i + row) % 2 == 0 ? CGColor(red: 0.84, green: 0.88, blue: 0.93, alpha: 1) : CGColor(red: 0.74, green: 0.79, blue: 0.86, alpha: 1)); c.fill(q)
                if let m = r.render(e) { c.draw(m, in: q.offsetBy(dx: 0, dy: e.height)) }
                for _ in 0..<Int(each * 120) { e.update(dt: 1 / 120) }
            }
        }
        try! NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
    }

    static func writeOutfits(to path: String) {
        let k = 1.6, w = ElfRenderer.size.width * k, h = ElfRenderer.size.height * k, kinds: [Weather] = [.spring, .rain, .snow, .sunny, .starry, .blossom, .fog, .wind]
        let c = CGContext(data: nil, width: Int(w) * Species.residents.count, height: Int(h) * kinds.count, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        for (row, weather) in kinds.enumerated() { for (i, sp) in Species.residents.enumerated() {
            let e = Elf(sp), r = ElfRenderer(pixelsPerUnit: k, species: sp)
            e.controlled = i < 3; e.weather = weather; e.gust = weather == .wind ? 0.9 : 0; e.minX = -5000; e.maxX = 5000; e.place(at: 0)
            e.perform(i == 1 ? .walk : i == 2 ? .wave : i < 6 ? .idle : .sit)
            if i == 1 { e.goal = 4000 }
            if i > 2 { e.habit = (i - 2) % 4 }
            for _ in 0..<150 { e.update(dt: 1 / 120) }
            let q = CGRect(x: Double(i) * w, y: Double(kinds.count - 1 - row) * h, width: w, height: h)
            c.setFillColor((i + row) % 2 == 0 ? CGColor(red: 0.84, green: 0.88, blue: 0.93, alpha: 1) : CGColor(red: 0.3, green: 0.37, blue: 0.48, alpha: 1)); c.fill(q)
            if let m = r.render(e) { c.draw(m, in: q) }
        } }
        try! NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
    }

    /// Movements frame by frame, 0.1 s apart, plus a check that planted feet stay where they are
    static func writeMotion(to path: String) {
        let k = 1.0, w = ElfRenderer.size.width * k, h = ElfRenderer.size.height * k, cols = 20
        typealias Row = (Species, Double, (Elf) -> Void)
        let list: [Row] = [(.elf, 0, { $0.perform(.walk); $0.goal = 62 }), (.penguin, 1, { $0.perform(.walk); $0.goal = 400 }), (.fox, 0, { $0.perform(.run); $0.goal = 130 }),
                           (.bear, 0, { $0.perform(.sit) }), (.frost, 0, { $0.perform(.stretch) }), (.deer, 0, { $0.perform(.peek) }), (.bunny, 0, { $0.perform(.jump) }),
                           (.mushroom, 0, { $0.fall(from: 90) }), (.elf, 0.2, { $0.fall(from: 400) })]
        let c = CGContext(data: nil, width: Int(w) * cols, height: Int(h) * list.count, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        for (row, (sp, skip, go)) in list.enumerated() {
            let e = Elf(sp), r = ElfRenderer(pixelsPerUnit: k, species: sp)
            e.controlled = true; e.minX = -500; e.maxX = 900; e.place(at: 0)
            for _ in 0..<240 { e.update(dt: 1 / 120) }
            go(e); for _ in 0..<Int(skip * 120) { e.update(dt: 1 / 120) }
            for i in 0..<cols {
                let q = CGRect(x: Double(i) * w, y: Double(list.count - 1 - row) * h, width: w, height: h)
                c.setFillColor((i + row) % 2 == 0 ? CGColor(red: 0.84, green: 0.88, blue: 0.93, alpha: 1) : CGColor(red: 0.74, green: 0.79, blue: 0.86, alpha: 1)); c.fill(q)
                if let m = r.render(e) { c.draw(m, in: q.offsetBy(dx: 0, dy: min(30, e.height * 0.3))) }
                for _ in 0..<12 { e.update(dt: 1 / 120) }
            }
        }
        for (sp, how) in [(Species.elf, Elf.Action.walk), (.penguin, .walk), (.fox, .run)] {
            let e = Elf(sp); e.controlled = true; e.minX = -9000; e.maxX = 9000; e.place(at: 0); e.perform(how); e.goal = how == .run ? 400 : 200
            var slip = 0.0, far = 0.0
            while e.goal != nil {
                let a = (0...1).map { e.x + e.foot($0).x }, low = (0...1).map { e.foot($0).y < 0.05 }, x = e.x
                e.update(dt: 1 / 120)
                let moved = (0...1).filter { low[$0] && e.foot($0).y < 0.05 }.map { abs(e.x + e.foot($0).x - a[$0]) }.min() ?? 0
                slip += moved; far += abs(e.x - x)
            }
            print(sp, how, String(format: "slip of the planted foot over the whole trip: %.0f%%, stopped %.1f from the goal", slip / far * 100, abs(e.x - (how == .run ? 400 : 200))))
        }
        try! NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
    }

    /// A visit on balloons, a ride on a dragged window, and the way back down when the window closes.
    /// Each entry of the storyboard shows the same desk; the window positions come from a script.
    static func writeVisit(to path: String) {
        let w = 900.0, h = 560.0, cols = 3, rows = 6
        let c = CGContext(data: nil, width: Int(w) * cols, height: Int(h) * rows, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let g = Ground(minX: 60, maxX: 840, y: 40, isDock: true), s = DockSurface(), d = Director(scale: 2), l = WindowLedges(scale: 2)
        s.setGround(g); d.setGround(g); s.layer.zPosition = 10; l.layer.zPosition = 10
        d.layer.addSublayer(s.layer); d.layer.addSublayer(l.layer)
        d.ceiling = h; d.snowHeight = { s.snowHeight(at: $0) }; d.ledgeSnow = { l.snowHeight(id: $0, x: $1) }; d.visiting = false; d.workerVisits = false
        d.setCast([.elf, .frost, .fox, .penguin, .bear]); d.setPets(PetKind.allCases); d.weather = .snow
        var list = [WindowFrame(id: 1, rect: CGRect(x: 90, y: 130, width: 420, height: 190)), WindowFrame(id: 2, rect: CGRect(x: 560, y: 110, width: 300, height: 290))]
        var n = 0
        func run(_ secs: Double, move: (Double) -> Void = { _ in }) {
            for _ in 0..<Int(secs * 60) {
                move(1 / 60)
                s.update(dt: 1 / 60, weather: .snow, density: .medium)
                l.update(dt: 1 / 60, windows: list, elapsed: 1 / 60, width: w, floor: 70, weather: .snow, density: .medium, depth: 0.8)
                d.setLedges(l.ledges); d.update(dt: 1 / 60, cursor: nil)
            }
        }
        func shot(_ what: String) {
            c.saveGState(); c.translateBy(x: Double(n % cols) * w, y: Double(rows - 1 - n / cols) * h); c.clip(to: CGRect(x: 0, y: 0, width: w - 4, height: h - 4))
            c.setFillColor(CGColor(red: 0.3, green: 0.45, blue: 0.4, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: w, height: h))
            for f in list.reversed() { c.setFillColor(f.id == 1 ? CGColor(red: 0.93, green: 0.94, blue: 0.97, alpha: 1) : CGColor(red: 0.18, green: 0.19, blue: 0.24, alpha: 1)); c.addPath(CGPath(roundedRect: f.rect, cornerWidth: 14, cornerHeight: 14, transform: nil)); c.fillPath() }
            inOrder(d.layer); d.layer.render(in: c); c.restoreGState()
            print(n, what, d.actors.map { "\($0.elf.species) \($0.elf.action)@\($0.elf.perch.map(String.init) ?? "dock")" }.joined(separator: ", "))
            n += 1
        }
        run(60)
        for e in d.home { if e.species == .frost || e.species == .penguin { d.travel(e, to: e.species == .frost ? 1 : 2) } }
        run(1.3); shot("filling balloons"); run(1.2); shot("taking off"); run(1.2); shot("flying"); run(1.2); shot("almost there"); run(0.9); shot("arriving"); run(14); shot("settled")
        func drag(_ vx: Double, _ vy: Double) -> (Double) -> Void { { dt in list[0] = WindowFrame(id: 1, rect: list[0].rect.offsetBy(dx: vx * dt, dy: vy * dt)) } }
        run(0.35, move: drag(240, 160)); shot("window dragged"); run(0.3, move: drag(-260, 0)); shot("and back"); run(1.5); shot("at rest")
        list.insert(WindowFrame(id: 3, rect: CGRect(x: 60, y: 120, width: 520, height: 330)), at: 0); run(0.5); shot("another window in front"); run(3)
        list.swapAt(0, 1); run(0.5); shot("switched back"); list.removeAll { $0.id == 3 }; run(0.2)
        list.removeAll { $0.id == 1 }; run(0.3); shot("closed"); run(0.45); shot("falling"); run(0.9); shot("landing"); run(1); shot("landed")
        d.callHome(); run(3.6); shot("called home"); run(9); shot("home")
        try! NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
    }

    /// Numbers only: how far things trail behind a dragged window, and half an hour of windows coming, going, moving and covering each other
    /// render(in:) draws sublayers in array order; the screen goes by zPosition
    private static func inOrder(_ l: CALayer) { l.sublayers = l.sublayers?.enumerated().sorted { ($0.element.zPosition, $0.offset) < ($1.element.zPosition, $1.offset) }.map(\.element) }

    /// Close-up of one trip by balloon, in several weathers
    static func writeFlight(to path: String) {
        let w = 300.0, h = 330.0, z = 2.0, times = [0.5, 0.9, 0.7, 0.7, 0.7, 0.8, 0.7, 0.9], looks: [(Weather, Species)] = [(.snow, .elf), (.rain, .rooster), (.wind, .snake), (.spring, .dragon)]
        let c = CGContext(data: nil, width: Int(w * z) * times.count, height: Int(h * z) * looks.count, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        for (q, look) in looks.enumerated() {
            let (weather, who) = look, g = Ground(minX: 10, maxX: 290, y: 24, isDock: true), s = DockSurface(), d = Director(scale: 2), l = WindowLedges(scale: 2), win = CGRect(x: 60, y: 40, width: 230, height: 130)
            s.setGround(g); d.setGround(g); s.layer.zPosition = 10; d.layer.addSublayer(s.layer); d.ceiling = 2000; d.snowHeight = { s.snowHeight(at: $0) }; d.visiting = false; d.workerVisits = false
            d.setCast([who]); d.setPets([.dog, .cat]); d.weather = weather
            func run(_ secs: Double) { for _ in 0..<Int(secs * 60) { s.update(dt: 1 / 60, weather: weather, density: .medium); l.update(dt: 1 / 60, windows: [WindowFrame(id: 1, rect: win)], elapsed: 1 / 60, width: 1200, floor: 0, weather: .none, density: .light, depth: 1); d.setLedges(l.ledges); d.update(dt: 1 / 60, cursor: nil) } }
            run(20); d.actors[0].elf.perform(.idle); d.travel(d.actors[0].elf, to: 1)
            for (i, t) in times.enumerated() {
                run(t)
                c.saveGState(); c.scaleBy(x: z, y: z); c.translateBy(x: Double(i) * w, y: Double(looks.count - 1 - q) * h); c.clip(to: CGRect(x: 0, y: 0, width: w - 2, height: h - 2))
                c.setFillColor(CGColor(red: 0.42, green: 0.55, blue: 0.6, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: w, height: h))
                let top = l.ledges[0].y; c.setFillColor(CGColor(gray: 0.95, alpha: 1)); c.fill(CGRect(x: 60, y: 40, width: 230, height: top - 40))
                inOrder(d.layer); d.layer.render(in: c); c.restoreGState()
            }
        }
        try! NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
    }

    static func stress(minutes: Double = 15, crowd: Bool = false) {
        var here: [Int: Int] = [:], seen: Set<Species> = []
        for (name, fps, lead) in [("30 fps, no prediction", 30.0, 0.0), ("60 fps, no prediction", 60, 0), ("60 fps, predicted", 60, 1.0 / 60)] {
            let l = WindowLedges(scale: 1); l.lead = lead
            var worst = 0.0, sum = 0.0, n = 0.0
            func at(_ t: Double) -> Double { 300 + 220 * sin(t * 3.2) } // a lively drag, up to 700 points/s
            for i in 0..<Int(fps * 10) {
                let t = Double(i) / fps
                l.update(dt: 1 / fps, windows: [WindowFrame(id: 1, rect: CGRect(x: at(t), y: 100, width: 400, height: 300))], elapsed: 1 / fps, width: 1600, floor: 0, weather: .snow, density: .light, depth: 1)
                for q in 0..<Int(60 / fps) where i > 5 { // what the display shows meanwhile, one refresh later
                    let e = abs(l.ledges[0].left - at(t + Double(q + 1) / 60)); worst = max(worst, e); sum += e; n += 1
                }
            }
            print(name, String(format: "off by %.1f points on average, %.1f at worst", sum / n, worst))
        }
        let g = Ground(minX: 126, maxX: 1582, y: 88, isDock: true), d = Director(scale: 1), l = WindowLedges(scale: 1)
        d.setGround(g); d.ceiling = 1070; d.ledgeSnow = { l.snowHeight(id: $0, x: $1) }; d.weather = .snow
        d.setPets(PetKind.allCases)
        if crowd { d.invite(Species.residents, choice: 7) } else { d.setCast(Species.residents); d.setPets(PetKind.allCases) }
        var list: [WindowFrame] = [], next = 1, trips = 0, falls = 0, onWindows = 0.0, stuck: [String: Double] = [:], bad: Set<String> = [], was = Set<String>(), fell = Set<String>(), slips = 0, lying: [String: Double] = [:], helped = 0, helping = false
        let fps = 30.0
        for i in 0..<Int(minutes * 60 * fps) {
            let r = Double.random(in: 0...1) * fps
            if r < 0.03, list.count < 4 { list.insert(WindowFrame(id: next, rect: CGRect(x: .random(in: 0...1100), y: .random(in: 120...400), width: .random(in: 250...900), height: .random(in: 150...650))), at: 0); next += 1 }
            else if r < 0.05, !list.isEmpty { list.remove(at: .random(in: list.indices)) }
            else if r < 0.07, !list.isEmpty { list.insert(list.remove(at: .random(in: list.indices)), at: 0) }
            if !list.isEmpty, Int(Double(i) / fps) % 20 < 2 { list[0] = WindowFrame(id: list[0].id, rect: list[0].rect.offsetBy(dx: sin(Double(i) * 0.05) * 14, dy: cos(Double(i) * 0.05) * 6)) }
            l.update(dt: 1 / fps, windows: list, elapsed: 1 / fps, width: 1710, floor: 118, weather: .snow, density: .light, depth: 0.8)
            if i % Int(100 * fps) == 0 { d.weather = Weather.allCases[(i / Int(100 * fps)) % Weather.allCases.count] }
            d.setLedges(l.ledges); d.update(dt: 1 / fps, cursor: nil)
            if d.rescue?.arrived == true { if !helping { helped += 1 }; helping = true } else { helping = false }
            if d.visitors > 0 { onWindows += 1 / fps }
            for a in d.actors {
                let e = a.elf, name = "\(e.species)"
                if a.trip != nil { if was.insert(name).inserted { trips += 1 } } else { was.remove(name) }
                if e.action == .fall { if fell.insert(name).inserted { falls += 1 } } else { fell.remove(name) }
                if e.isDown { if lying[name, default: 0] == 0 { slips += 1 }; lying[name, default: 0] += 1 / fps; if lying[name]! > 9 { bad.insert(name + " stays on the ground") } } else { lying[name] = 0 }
                if i % Int(100 * fps) > Int(8 * fps), e.outfit != Outfit(d.weather, e.species) || e.dressed < 0.5 { bad.insert(name + " wears the wrong clothes") }
                stuck[name] = e.controlled ? stuck[name, default: 0] + 1 / fps : 0
                if stuck[name]! > 75 { bad.insert(name + " never released") }
                if a.trip == nil, e.action == .float || e.action == .hold { bad.insert(name + " left hanging") }
                if !e.x.isFinite || !e.height.isFinite || !e.hip.y.isFinite || e.height > 1400 { bad.insert(name + " out of range") }
                if e.perch == nil, e.action != .fall, e.height == 0, e.x < e.minX - 1 || e.x > e.maxX + 1 { bad.insert(name + " beside the Dock") }
            }
            for p in d.pets where p.pet.hanging && !p.gone && !d.actors.contains(where: { $0.trip?.pet === p }) { bad.insert("\(p.pet.kind) left hanging") }
            if crowd { let n = d.actors.filter { $0.trip == nil }.count; here[n, default: 0] += 1; seen.formUnion(d.actors.map(\.elf.species)); if d.actors.count > 9 { bad.insert("too many") } }
        }
        print("\(Int(minutes)) minutes:", trips, "trips,", falls, "falls off windows,", slips, "slips and trips,", helped, "helped up,", Int(onWindows / minutes / 0.6), "% of the time someone was on a window, balloons left:", d.balloons.count, "problems:", bad.isEmpty ? "none" : bad.sorted().description)
        if crowd { print("choice 7, on the ground at once:", here.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value * 100 / Int(minutes * 60 * fps)) %" }.joined(separator: ", "), "- species seen:", seen.count, "of", Species.residents.count) }
    }

    /// Two overlapping windows taking turns in front must not make anyone fall; closing them must
    static func switching() {
        let d = Director(scale: 1), l = WindowLedges(scale: 1)
        d.setGround(Ground(minX: 126, maxX: 1582, y: 88, isDock: true)); d.ceiling = 1070; d.visiting = false; d.setCast([.elf, .fox, .bear]); d.setPets(PetKind.allCases)
        var list = [WindowFrame(id: 1, rect: CGRect(x: 300, y: 200, width: 700, height: 400)), WindowFrame(id: 2, rect: CGRect(x: 200, y: 180, width: 900, height: 600))], falls = 0, unseen = 0.0
        func run(_ secs: Double) {
            for _ in 0..<Int(secs * 60) {
                l.update(dt: 1 / 60, windows: list, elapsed: 1 / 60, width: 1710, floor: 118, weather: .none, density: .light, depth: 0.8)
                let before = d.actors.filter { $0.elf.action == .fall }.count
                d.setLedges(l.ledges); d.update(dt: 1 / 60, cursor: nil)
                falls += max(0, d.actors.filter { $0.elf.action == .fall }.count - before)
                if d.actors.contains(where: { $0.covered && $0.cover == 1 }) { unseen += 1 / 60 }
            }
        }
        run(1); d.travel(d.actors[0].elf, to: 1); run(9)
        let there = d.actors[0].elf.perch == 1
        for _ in 0..<10 { list.swapAt(0, 1); run(1.5) }
        print("switching windows 10 times:", there ? "" : "(nobody went up!)", falls, "falls,", String(format: "hidden for %.1f of 15 s,", unseen), "still up there:", d.actors[0].elf.perch == 1)
        let keep = list; list = []; run(0.1); list = keep; run(0.5)
        print("window list gone for 0.1 s:", falls, "falls")
        list.removeAll { $0.id == 1 }; run(1)
        print("window closed:", falls, "falls, parachutes:", d.chutes.count)
        // What really happens on closing: the next window comes to the front while the old one is still fading out
        for (name, hiddenFor) in [("closed while the next window comes forward", 0.2), ("closed after a while behind another window", 5)] {
            run(10); list = [keep[0].id == 1 ? keep[0] : keep[1]]; run(0.5)
            d.travel(d.actors[0].elf, to: 1); run(9)
            let up = d.actors[0].elf.perch == 1
            falls = 0; list.insert(WindowFrame(id: 2, rect: CGRect(x: 200, y: 180, width: 900, height: 600)), at: 0); run(hiddenFor)
            list.removeAll { $0.id == 1 }; run(1)
            print(name + ":", up ? "" : "(nobody went up!)", falls, "falls, by balloon:", d.actors[0].trip != nil, "parachutes:", d.chutes.count, "visible:", d.actors[0].cover < 0.1)
        }
        run(12); print("afterwards: height", d.actors[0].elf.height, "parachutes left:", d.chutes.count)
    }

    static func bench(_ weather: Weather = .snow) {
        let g = Ground(minX: 126, maxX: 1582, y: 88, isDock: true), s = DockSurface(), d = Director(scale: 2)
        s.setGround(g); d.setGround(g)
        d.snowHeight = { s.snowHeight(at: $0) }; d.onStep = { s.press(x: $0) }
        d.setCast(Species.residents); d.setPets(PetKind.allCases); d.weather = weather
        var a = 0.0, b = 0.0, rest = [Double](repeating: 0, count: Species.residents.count)
        let secs = 300.0
        var crowded = 0.0
        for _ in 0..<Int(secs * 60) {
            let t = CFAbsoluteTimeGetCurrent(); s.update(dt: 1 / 60, weather: weather, density: .light)
            let u = CFAbsoluteTimeGetCurrent(); d.update(dt: 1 / 60, cursor: nil)
            a += u - t; b += CFAbsoluteTimeGetCurrent() - u
            crowded += Double(d.crowdedSeats) / 60
            for (i, r) in d.restingNow.enumerated() where r { rest[i] += 1 / 60 / secs }
        }
        print(String(format: "snow %.1f ms/s, characters %.1f ms/s, redraws: characters %d/s, pets %d/s", a / secs * 1000, b / secs * 1000, d.drawsElf / Int(secs), d.drawsPet / Int(secs)))
        print("resting:", rest.map { String(format: "%.0f%%", $0 * 100) }.joined(separator: " "), String(format: "average %.0f%%, seats overlapping for %.1f s", rest.reduce(0, +) / Double(rest.count) * 100, crowded))
    }

    static func writePlay(_ kind: String, to path: String) {
        let w = 640.0, h = kind == "fail" || kind == "ok" ? 180.0 : 120.0, rows = 14, greets: [String: Elf.Action] = ["shake": .shake, "five": .highFive, "hug": .hug, "bow": .bow]
        let gap = kind == "worker" ? 1.55 : kind == "fight" ? 0.8 : kind == "build" ? 2.1 : kind == "tease" ? 0.45 : 0.6
        let c = CGContext(data: nil, width: Int(w * 2), height: Int(h) * rows / 2, bitsPerComponent: 8, bytesPerRow: 0,
                          space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let g = Ground(minX: 10, maxX: 630, y: 26, isDock: true)
        let s = DockSurface(), d = Director(scale: 2)
        s.setGround(g); d.setGround(g)
        d.snowHeight = { s.snowHeight(at: $0) }; d.onStep = { s.press(x: $0) }; d.onDeposit = { s.hit(.snow, x: $0) }
        s.layer.zPosition = 10
        d.layer.addSublayer(s.layer)
        d.setCast(Species.residents)
        d.setPets(PetKind.allCases)
        d.weather = .snow
        for _ in 0..<(60 * 150) { s.update(dt: 1 / 60, weather: .snow, density: .light) }
        d.onSweep = { s.sweep(x: $0) }
        if kind == "slip" || kind == "trip" { // somebody falls, a neighbour comes to help
            d.weather = kind == "slip" ? .rain : .fog; d.helpChance = 1
            for _ in 0..<400 { d.update(dt: 1 / 60, cursor: nil) }
            d.cancelActivity(); let e = d.home.sorted { $0.x < $1.x }[4]
            e.perform(.run); for _ in 0..<25 { d.update(dt: 1 / 60, cursor: nil) }; e.perform(kind == "slip" ? .slip : .trip)
        } else if kind == "worker" { d.callWorker() } else if kind == "ok" { d.celebrate(seconds: 7, message: "✓ make test · 12s") } else if kind == "fail" { d.comfort(message: "✗ make test · it's okay, try again") } else if kind == "tease" { d.startCare(nil, fetch: false); d.everyone(.sit) } else if kind == "fetch" || kind == "pet" || kind == "petcat" { d.startCare(kind == "petcat" ? .cat : .dog, fetch: kind == "fetch") } else if kind == "rain" { d.weather = .rain; d.startGreet() } else if let g = greets[kind] { d.startGreet(g) } else if kind == "fight" { d.startFight() } else { d.startBuild() }
        var tick = 0.0
        for i in 0..<rows {
            for _ in 0..<Int(gap * 60) { s.update(dt: 1 / 60, weather: .snow, density: .light); 
                tick += 1 / 60.0
                // Teasing: the cursor sways to the right of the kitten
                d.update(dt: 1 / 60, cursor: kind == "tease" ? CGPoint(x: 330 + sin(tick * 2.1) * 45, y: 58 + sin(tick * 3.3) * 14) : nil)
            }
            c.saveGState()
            c.translateBy(x: Double(i % 2) * w, y: Double(rows / 2 - 1 - i / 2) * h)
            c.setFillColor(CGColor(red: 0.25, green: 0.33, blue: 0.42, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: w - 2, height: h - 2))
            c.clip(to: CGRect(x: 0, y: 0, width: w - 2, height: h - 2))
            d.layer.render(in: c)
            if kind == "tease" { c.setFillColor(CGColor(red: 1, green: 1, blue: 0.3, alpha: 1)); c.fillEllipse(in: CGRect(x: 327 + sin(tick * 2.1) * 45, y: 55 + sin(tick * 3.3) * 14, width: 6, height: 6)) }
            c.restoreGState()
        }
        let rep = NSBitmapImageRep(cgImage: c.makeImage()!)
        try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
    }

    /// One character per row, one action per column
    static func write(to path: String) {
        let shots: [(Elf.Action, Weather, Double)] = [
            (.idle, .none, 1), (.walk, .snow, 1.2), (.run, .none, 1.35), (.sit, .none, 2), (.wave, .none, 1), (.throwBall, .snow, 0.65),
            (.throwBall, .snow, 0.85), (.hit, .snow, 0.35), (.push, .snow, 1.4), (.cheer, .none, 0.8), (.slide, .none, 0.9), (.walk, .rain, 2),
        ]
        let k = 1.25, w = ElfRenderer.size.width * k, h = ElfRenderer.size.height * k
        let c = CGContext(data: nil, width: Int(w * Double(shots.count)), height: Int(h) * Species.allCases.count, bitsPerComponent: 8, bytesPerRow: 0,
                          space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        for (row, sp) in Species.allCases.enumerated() { for (i, s) in shots.enumerated() {
            let r = CGRect(x: Double(i) * w, y: Double(Species.allCases.count - 1 - row) * h, width: w, height: h)
            c.setFillColor((i + row) % 2 == 0 ? CGColor(red: 0.84, green: 0.88, blue: 0.93, alpha: 1) : CGColor(red: 0.2, green: 0.26, blue: 0.36, alpha: 1))
            c.fill(r)
            let e = Elf(sp)
            e.weather = s.1
            e.minX = -5000; e.maxX = 5000
            e.perform(s.0)
            if s.0 == .hit { e.snowed = 1.5 }
            for _ in 0..<Int(s.2 * 120) { e.update(dt: 1 / 120) }
            if let img = ElfRenderer(pixelsPerUnit: k, species: sp).render(e) { c.draw(img, in: r) }
        } }
        let rep = NSBitmapImageRep(cgImage: c.makeImage()!)
        try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))

        for sp in Species.residents { // time to draw one frame
            let e = Elf(sp), r = ElfRenderer(pixelsPerUnit: 2 * Elf.scale, species: sp), t = Date()
            for _ in 0..<300 { e.update(dt: 1 / 60); _ = r.render(e) }
            print(sp.rawValue, String(format: "%.2f ms/frame", Date().timeIntervalSince(t) / 300 * 1000))
        }
    }
}
