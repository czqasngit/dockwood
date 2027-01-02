import AppKit

/// Manages every character and choreographs group activities such as snowball fights and building snowmen
final class Director {
    let layer = CALayer()
    let scale: Double                 // screen pixel scale
    let k = Elf.scale
    var ground = Ground(minX: 0, maxX: 800, y: 0, isDock: false)

    final class Actor {
        let elf: Elf, renderer: ElfRenderer, layer = CALayer(), shadow = CALayer()
        var sinceDraw = 1.0, drawn: [Double] = []
        var trip: Trip?
        /// When they came
        var since = 0.0
        var lastY = 0.0, shaken = 0.0, stay = 60.0
        /// How far the windows in front hide them, 0...1
        var cover = 0.0, covered = false
        init(_ s: Species, scale: Double) { elf = Elf(s); renderer = ElfRenderer(pixelsPerUnit: scale * Elf.scale, species: s) }
    }
    var actors: [Actor] = []

    final class PetActor {
        let pet: Pet, renderer: PetRenderer, layer = CALayer(), shadow = CALayer()
        var sinceDraw = 1.0, drawn: [Double] = []
        var perch: Int?, lastY = 0.0, cover = 0.0, covered = false
        /// Its owner has left without it: fades out
        var gone = false, alpha = 1.0
        init(_ k: PetKind, scale: Double) { pet = Pet(k); renderer = PetRenderer(pixelsPerUnit: scale * Elf.scale, kind: k) }
    }
    var pets: [PetActor] = []

    // Visits to windows, see Visits.swift
    var ledges: [Ledge] = []
    var balloons: [Balloons] = [], known = Set<Int>(), meeting: Int?
    // Who is around, see Crowd.swift
    var guests: [Species] = [], wantedPets: [PetKind] = [], crowdChoice = 0, managed = false, settled = false
    var crowdIn = 1.0, swapIn = 75.0, lastSeen: [Species: Double] = [:]
    var chutes: [Parachute] = []
    /// Windows that just disappeared from under someone, and for how long
    var lost: [Int: Double] = [:]
    var visiting = true, visitIn = 5.0, chatIn = 0.0
    /// Top of the usable screen
    var ceiling = Double.infinity
    var ledgeSnow: (Int, Double) -> Double = { _, _ in 0 }
    var onLedgeStep: (Int, Double) -> Void = { _, _ in }
    /// Poses redrawn per frame; lower while a window is being dragged so that it is followed smoothly
    var drawBudget = 4
    var turn = 0
    // Spring
    var hatchling: Hatchling?, nextEgg = 22.0
    var onWater: (Int?, Double) -> Void = { _, _ in }
    // How they react to each other, see Society.swift
    var rescue: Rescue?, helpChance = 0.65, lookIn = 0.0, cues: [(who: Elf, what: Elf.Action, wait: Double)] = []
    struct Care { var owner: Elf, pet: Pet, fetch: Bool, stage = 0, time = 0.0, entered = false }
    struct Comfort { var sad: Elf, friend: Elf?, stage = 0, time = 0.0, entered = false }
    var party = 0.0
    var bubble: (layer: CALayer, who: Elf?, age: Double, hold: Double)?
    let cloud = CALayer()
    var drops: [CALayer] = [], cloudShown = 0.0, cloudWanted = false, cloudX = 0.0
    var careIn = 14.0
    let toyLayer = CALayer()
    var toyX = 0.0, toyY = 0.0, toyVX = 0.0, toyVY = 0.0

    struct Ball { let layer: CALayer; var x: Double, y: Double, vx: Double, vy: Double; weak var target: Elf? }
    struct Bit { let layer: CALayer; var x = 0.0, y = 0.0, vx = 0.0, vy = 0.0, life = 0.0 }
    var balls: [Ball] = [], bits: [Bit] = []
    var nextBit = 0
    var dodge: (who: Elf, how: Elf.Action, wait: Double)?
    let ballImage: CGImage, shadowImage: CGImage, dropImage: CGImage

    enum Activity {
        case none
        case fight(Fight)
        case build(Build)
        case greet(Greet)
        case care(Care)
        case comfort(Comfort)
    }
    struct Fight { var a: Elf, b: Elf, turn = 0, rounds = Int.random(in: 6...10), wait = 0.0, started = false, time = 0.0, ending = 0.0 }
    struct Build { var crew: [Elf], stage = 0, time = 0.0, entered = false }
    struct Greet { var a: Elf, b: Elf, kind: Elf.Action, stage = 0, time = 0.0, entered = false }
    struct Emote { let layer: CALayer; var x: Double, y: Double, perch: Int?, age = 0.0, phase = Double.random(in: 0...6) }
    var emotes: [Emote] = []
    var emoteImages: [CGImage] = []
    /// The same pair waits a while before greeting again
    var metAt: [Set<Species>: Double] = [:]
    var clock = 0.0
    var activity = Activity.none
    var idleFor = 0.0, nextEvent = 9.0, tidy = 0.0
    private(set) var snowman: Snowman?
    let rolling: Canvas
    var rollX = 0.0, rollY = 0.0, rollR = 0.0, rollAngle = 0.0

    var weather: Weather = .none { didSet { if weather != oldValue { weatherChanged() } } }
    var snowHeight: (Double) -> Double = { _ in 0 }
    var onStep: (Double) -> Void = { _ in }
    var onDeposit: (Double) -> Void = { _ in }

    init(scale: Double) {
        self.scale = scale
        func image(_ w: Double, _ h: Double, _ body: (CGContext) -> Void) -> CGImage {
            let c = CGContext(data: nil, width: Int(w * scale), height: Int(h * scale), bitsPerComponent: 8, bytesPerRow: 0, space: Palette.space,
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            c.scaleBy(x: scale, y: scale); body(c)
            return c.makeImage()!
        }
        ballImage = image(12, 12) { drawSnowball($0, at: CGPoint(x: 6, y: 6), radius: 5, roll: 0) }
        dropImage = image(6, 6) { c in
            c.setFillColor(rgb(0xA9CDEE, 0.85)); c.fillEllipse(in: CGRect(x: 0.5, y: 0.5, width: 5, height: 5))
            c.setFillColor(rgb(0xFFFFFF, 0.9)); c.fillEllipse(in: CGRect(x: 1.4, y: 2.8, width: 1.8, height: 1.6))
        }
        shadowImage = image(36, 8) { c in
            c.scaleBy(x: 1, y: 8.0 / 36)
            let m = CGPoint(x: 18, y: 18)
            c.drawRadialGradient(Palette.gradient([rgb(0x0B1A2A, 0.36), rgb(0x0B1A2A, 0)]), startCenter: m, startRadius: 0, endCenter: m, endRadius: 18, options: [])
        }
        emoteImages = [image(16, 16) { drawHeart($0) }, image(16, 16) { drawStar($0) }, image(16, 16) { drawPuff($0) }, image(16, 16) { drawSweat($0) },
                       image(16, 16) { c in c.translateBy(x: 8, y: 8); c.scaleBy(x: 0.72, y: 0.72); Meadow.Art.seed(c) }]
        toyLayer.contents = image(8, 8) { drawToy($0, at: CGPoint(x: 4, y: 4)) }
        toyLayer.bounds = CGRect(x: 0, y: 0, width: 8 * Elf.scale, height: 8 * Elf.scale)
        toyLayer.zPosition = 7
        toyLayer.isHidden = true
        layer.addSublayer(toyLayer)
        cloud.contents = image(58, 32) { drawCloud($0) }
        cloud.bounds = CGRect(x: 0, y: 0, width: 58, height: 32)
        cloud.zPosition = 14; cloud.opacity = 0
        layer.addSublayer(cloud)
        for _ in 0..<7 {
            let d = CALayer()
            d.backgroundColor = CGColor(srgbRed: 0.55, green: 0.72, blue: 0.94, alpha: 0.85); d.cornerRadius = 0.8
            d.bounds = CGRect(x: 0, y: 0, width: 1.6, height: 6); d.zPosition = 3; d.opacity = 0
            layer.addSublayer(d); drops.append(d)
        }
        rolling = Canvas(CGSize(width: 40, height: 40), scale: scale)
        rolling.layer.zPosition = 3
        rolling.layer.isHidden = true
        layer.addSublayer(rolling.layer)
        for _ in 0..<48 {
            let l = CALayer()
            l.contents = ballImage; l.isHidden = true; l.zPosition = 8
            layer.addSublayer(l)
            bits.append(Bit(layer: l))
        }
    }

    // MARK: Characters

    func setCast(_ cast: [Species]) {
        guard actors.map(\.elf.species) != cast else { return }
        cancelActivity()
        for a in actors where !cast.contains(a.elf.species) { if let t = a.trip { endTrip(a, t) }; a.layer.removeFromSuperlayer(); a.shadow.removeFromSuperlayer() }
        actors = cast.enumerated().map { i, s in
            if let old = actors.first(where: { $0.elf.species == s }) { return old }
            let a = makeActor(s)
            a.elf.place(at: mix(a.elf.minX + 40, a.elf.maxX - 40, (Double(i) + 0.5) / Double(cast.count)))
            return a
        }
    }

    func makeActor(_ s: Species) -> Actor {
        let a = Actor(s, scale: scale)
        a.layer.contentsScale = scale
        a.layer.anchorPoint = CGPoint(x: ElfRenderer.origin.x / ElfRenderer.size.width, y: ElfRenderer.origin.y / ElfRenderer.size.height)
        a.layer.bounds = CGRect(x: 0, y: 0, width: ElfRenderer.size.width * k, height: ElfRenderer.size.height * k)
        a.shadow.contents = shadowImage
        a.shadow.bounds = CGRect(x: 0, y: 0, width: 36, height: 8)
        layer.addSublayer(a.shadow); layer.addSublayer(a.layer)
        a.elf.weather = weather
        limit(a.elf)
        a.elf.findSeat = { [unowned self, unowned e = a.elf] in seat(for: e) }
        a.elf.onStep = { [unowned self, unowned e = a.elf] x in
            if let p = e.perch { onLedgeStep(p, x * k) } else { onStep(x * k) }
        }
        a.elf.onLand = { [unowned self, unowned e = a.elf] in burst(e.x, 2, 8) }
        a.elf.onEvent = { [unowned self, unowned e = a.elf] in happened($0, to: e) }
        return a
    }

    /// Pets only appear when their owner is present
    func setPets(_ wanted: [PetKind]) {
        wantedPets = wanted
        let kinds = wanted.filter { k in actors.contains { $0.elf.species == k.owner } }
        guard pets.filter({ !$0.gone }).map(\.pet.kind) != kinds else { return }
        if case .care = activity { cancelActivity() }
        for p in pets where !kinds.contains(p.pet.kind) { p.gone = true; p.pet.controlled = false }
        pets = pets.filter(\.gone) + kinds.map { kind in
            if let old = pets.first(where: { !$0.gone && $0.pet.kind == kind }) { return old }
            let p = PetActor(kind, scale: scale), z = PetRenderer.size, o = PetRenderer.origin
            p.layer.contentsScale = scale
            p.layer.anchorPoint = CGPoint(x: o.x / z.width, y: o.y / z.height)
            p.layer.bounds = CGRect(x: 0, y: 0, width: z.width * k, height: z.height * k)
            p.shadow.contents = shadowImage
            p.shadow.bounds = CGRect(x: 0, y: 0, width: 32, height: 6)
            p.shadow.zPosition = 1
            layer.addSublayer(p.shadow); layer.addSublayer(p.layer)
            limit(p.pet)
            p.pet.place(at: owner(of: p.pet)!.x - 34)
            return p
        }
    }

    func owner(of p: Pet) -> Elf? { actors.first { $0.elf.species == p.kind.owner }?.elf }
    func limit(_ p: Pet) { p.minX = (ground.minX + 14) / k; p.maxX = (ground.maxX - 14) / k }

    func updatePets(_ dt: Double) {
        for a in pets where a.gone {
            if a.pet.height > 0 { a.alpha = 0 } // floated off the screen
            a.alpha -= dt / 0.5
            a.layer.opacity = Float(max(0, a.alpha) * (1 - a.cover)); a.shadow.opacity = a.layer.opacity
            if a.alpha <= 0 { a.layer.removeFromSuperlayer(); a.shadow.removeFromSuperlayer() }
        }
        pets.removeAll { $0.gone && $0.alpha <= 0 }
        for a in pets where !a.gone {
            guard let o = owner(of: a.pet) else { continue }
            let p = a.pet, near = a.perch == o.perch && o.action != .fall // otherwise wait where it is
            p.prey = lastCursor.map { Vec(x: $0.x / k, y: ($0.y - stand(a.perch, p.x)) / k) }
            p.preyMoving = cursorSpeed > 45
            let n = max(1, Int((dt * 120).rounded(.up)))
            for _ in 0..<n { p.update(dt: dt / Double(n), owner: near ? o.x : p.x + 30, ownerDir: near ? o.pose.yaw : 0, ownerSpeed: near ? o.vx : 0, close: near && weather.isWet) }
            a.sinceDraw += dt
            if a.sinceDraw > (p.isLively ? 0.03 : 0.055), a.cover < 1 {
                a.sinceDraw = 0
                let now = p.visible(k * scale)
                if changed(now, a.drawn) { a.drawn = now; drawsPet += 1; a.layer.contents = a.renderer.render(p) }
            }
            let y = stand(a.perch, p.x), sq = max(-0.2, min(0.2, p.squash)), s = max(0.4, 1 - p.height / 50)
            a.lastY = y
            a.layer.position = CGPoint(x: p.x * k, y: y + p.height * k)
            a.layer.setAffineTransform(CGAffineTransform(scaleX: 1 - sq * 0.6, y: 1 + sq))
            let seen = 1 - a.cover
            a.layer.opacity = Float(seen); a.shadow.opacity = Float(p.height > 120 ? 0 : seen)
            a.layer.zPosition = p.height > 120 || p.hanging ? 16 : 5
            a.shadow.position = CGPoint(x: p.x * k, y: y)
            a.shadow.setAffineTransform(CGAffineTransform(scaleX: s, y: s))
        }
    }

    func setGround(_ g: Ground) { ground = g; for a in actors where a.elf.perch == nil { limit(a.elf) }; for p in pets where p.perch == nil { limit(p.pet) } }

    func limit(_ e: Elf) { e.minX = (ground.minX + 14) / k; e.maxX = (ground.maxX - 14) / k }

    func everyone(_ a: Elf.Action) {
        cancelActivity()
        idleFor = 0
        for e in present where a != .slide || (e.species == .penguin && !weather.isWet) { e.perform(a) }
    }

    var umbrellas: [(x: Double, y: Double, half: Double)] {
        actors.filter { $0.elf.pose.umbrella > 0.6 && $0.cover < 0.5 }.map {
            let e = $0.elf, c = e.canopy
            return (x: (e.x + c.x) * k, y: stand(e.perch, e.x) + (e.height + c.y + 11) * k, half: 31 * k)
        }
    }

    func footY(_ x: Double) -> Double { ground.y + (ground.isDock ? sunk(snowHeight(x * k)) : 0) }
    /// Feet sink a little, but never disappear in deep snow
    func sunk(_ h: Double) -> Double { max(h * 0.55, h - 5) }

    /// Thunder makes whoever is up and about duck for a moment
    func startle() {
        for e in present where !e.controlled && !e.isResting && e.height == 0 && Double.random(in: 0...1) < 0.7 { e.perform(.duck) }
    }

    func weatherChanged() {
        actors.forEach { $0.elf.weather = weather }
        if weather != .snow { cancelActivity() }
        nextEvent = 9; idleFor = 0
    }

    /// Only redraw when some part has moved by more than about half a pixel
    func changed(_ a: [Double], _ b: [Double]) -> Bool {
        guard a.count == b.count else { return true }
        for i in a.indices where abs(a[i] - b[i]) > 0.45 { return true }
        return false
    }

    /// Pairs of seated characters that cover each other
    var crowdedSeats: Int {
        let r = home.filter { $0.isResting && $0.pose.sit > 0.9 }.map(\.x).sorted()
        return zip(r, r.dropFirst()).filter { $1 - $0 < 38 }.count
    }
    var restingNow: [Bool] { actors.map(\.elf.isResting) }
    private(set) var drawsElf = 0, drawsPet = 0
    var lastCursor: CGPoint?, cursorSpeed = 0.0

    // MARK: Per frame

    func update(dt: Double, cursor: CGPoint?) {
        if let c = cursor, let l = lastCursor { cursorSpeed = mix(cursorSpeed, hypot(c.x - l.x, c.y - l.y) / dt, 1 - exp(-10 * dt)) }
        lastCursor = cursor
        holdOn(dt)
        direct(dt)
        updateCrowd(dt)
        planVisits(dt)
        updateTrips(dt)
        updateChats(dt)
        updateSociety(dt)
        updateSpring(dt)
        turn += 1
        var budget = drawBudget
        for q in actors.indices { // start with a different one each frame, so that nobody waits long for a redraw
            let i = (q + turn) % actors.count, a = actors[i], e = a.elf
            e.gust = weather == .wind ? 0.75 + 0.35 * sin(clock * 0.7) + 0.2 * sin(clock * 1.9 + e.x * 0.01) : 0
            e.cursor = cursor.map { Vec(x: $0.x / k - e.x, y: ($0.y - a.lastY) / k - 50) }
            // Integrate springs in small steps so dropped frames stay stable
            let n = max(1, Int((dt * 120).rounded(.up)))
            for _ in 0..<n { e.update(dt: dt / Double(n)) }
            // Position updates every frame. Redrawing poses is the main CPU cost, so slow ones redraw less often, more so in a crowd
            let crowd = actors.count > 5
            let interval = e.isLively ? 0.032 : e.action == .nap && e.pose.sit > 0.95 ? 0.13 : e.action == .sit && e.pose.sit > 0.95 ? (crowd ? 0.085 : 0.06) : crowd ? 0.06 : 0.045
            a.sinceDraw += dt
            if a.sinceDraw > interval, budget > 0, a.cover < 1 {
                a.sinceDraw = 0
                let now = e.visible(k * scale)
                if changed(now, a.drawn) { a.drawn = now; drawsElf += 1; budget -= 1; a.layer.contents = a.renderer.render(e) }
            }
            let y = stand(e.perch, e.x), sq = max(-0.22, min(0.22, e.squash))
            a.lastY = y
            a.layer.position = CGPoint(x: e.x * k, y: y + e.height * k)
            a.layer.setAffineTransform(CGAffineTransform(scaleX: 1 - sq * 0.6, y: 1 + sq))
            a.layer.opacity = Float(1 - a.cover)
            a.layer.zPosition = (e.action == .fall || e.action == .float ? 16 : e.pose.sit > 0.5 || e.isDown ? 12 : e.controlled ? 6 : 4) + Double(i) * 0.1 // legs hang in front of the snow when seated
            let s = max(0.35, 1 - e.height / 60)
            a.shadow.position = CGPoint(x: e.x * k, y: y)
            a.shadow.opacity = Float(e.height > 120 ? 0 : s * (1 - e.pose.sit * 0.5) * (1 - a.cover))
            a.shadow.setAffineTransform(CGAffineTransform(scaleX: s, y: s))
            a.shadow.zPosition = 1
        }
        updatePets(dt)
        chutes.removeAll { if $0.update(dt) { return false }; $0.layer.removeFromSuperlayer(); return true }
        updateWorker(dt)
        updateBalls(dt)
        updateSnowman(dt)
        updateEmotes(dt)
        updateBubble(dt)
        updateCloud(dt)
    }

    // MARK: Choreography

    var isBusy: Bool { if case .none = activity { return false }; return true }

    func direct(_ dt: Double) {
        clock += dt
        switch activity {
        case .none:
            if party > 0 { return keepPartying(dt) }
            if meet() { return }
            careIn -= dt
            if careIn < 0, care() { return }
            spread(dt)
            guard weather == .snow, ground.isDock else { return }
            idleFor += dt
            if idleFor > nextEvent, home.count > 1 {
                if snowman == nil && Bool.random() { startBuild() } else { startFight() }
            }
        case .fight(var f): stepFight(&f, dt)
        case .build(var b): stepBuild(&b, dt)
        case .greet(var g): stepGreet(&g, dt)
        case .care(var c): stepCare(&c, dt)
        case .comfort(var c): stepComfort(&c, dt)
        }
    }

    /// Keep standing characters from overlapping
    func spread(_ dt: Double) {
        tidy += dt
        guard tidy > 0.8 else { return }
        tidy = 0
        let still: Set<Elf.Action> = [.idle, .sit, .wave, .reach, .nap, .dance, .stretch, .peek, .yawn, .scratch, .think, .shiver, .wipe, .fan, .point]
        let list = present
        for i in list.indices { for j in list.indices where j > i && list[i].perch == list[j].perch {
            var a = list[i], b = list[j]
            if b.isResting && !a.isResting { swap(&a, &b) } // let whoever is sitting stay
            guard !a.controlled, !b.controlled, abs(a.x - b.x) < 38, still.contains(a.action), still.contains(b.action) else { continue }
            let away = b.x >= a.x ? 1.0 : -1.0
            var to = b.x + away * 70
            if to > b.maxX - 30 || to < b.minX + 30 { to = a.x - away * 70 }
            send(b, to, .walk)
        } }
    }

    func seat(for e: Elf) -> Double? {
        let taken = actors.map(\.elf).filter { $0 !== e && $0.perch == e.perch && ($0.isResting || $0.goal != nil) }.map { $0.goal ?? $0.x }
        for d in stride(from: 0.0, through: 700, by: 6) {
            for x in [e.x + d, e.x - d] where x > e.minX + 30 && x < e.maxX - 30 && taken.allSatisfy({ abs($0 - x) > 50 }) { return x }
        }
        return nil
    }

    func send(_ e: Elf, _ x: Double, _ how: Elf.Action) {
        e.perform(how)
        e.goal = min(max(x, e.minX + 28), e.maxX - 28)
    }

    func release(_ list: [Elf]) { for e in list { e.controlled = false; e.goal = nil; e.onThrow = nil } }

    func finish() {
        activity = .none
        idleFor = 0
        nextEvent = .random(in: 14...28)
        rolling.layer.isHidden = true
    }

    /// calm: everyone stops and stands still
    func cancelActivity(calm: Bool = true) {
        switch activity {
        case .none: return
        case .fight(let f): release([f.a, f.b])
        case .greet(let g): release([g.a, g.b])
        case .care(let c): endCare(c)
        case .comfort(let c): endComfort(c)
        case .build(let b):
            release(b.crew)
            if b.stage < 7 { snowman?.canvas.layer.removeFromSuperlayer(); snowman = nil }
        }
        if calm { for e in present { e.faceTo = nil; e.perform(.idle) } }
        finish()
    }

    // MARK: Celebrating and comforting

    /// Everyone cheers and dances
    func celebrate(seconds: Double, message: String?) {
        cancelActivity()
        party = seconds
        for e in present { e.faceTo = nil; e.perform([.cheer, .dance, .jump].randomElement()!) }
        if let message { say(message, by: home.randomElement(), hold: min(seconds, 7)) }
    }

    func keepPartying(_ dt: Double) {
        party -= dt
        for e in present where ![.cheer, .dance, .jump].contains(e.action) && e.height == 0 { e.perform([.cheer, .cheer, .dance, .jump].randomElement()!) }
        for p in pets.map(\.pet) where p.action == .idle || p.action == .nap { p.perform(p.kind == .dog ? [.hop, .spin].randomElement()! : .happy) }
        if Double.random(in: 0...1) < dt * 1.6, let e = present.randomElement() { emote(e.x + .random(in: -12...12), 84, Int.random(in: 0...1), perch: e.perch) }
        if party <= 0 { present.forEach { $0.perform(.idle) }; idleFor = 0 }
    }

    /// Something failed: one character sulks under a rain cloud, another runs over with an umbrella and pats them
    func comfort(message: String?) {
        cancelActivity()
        party = 0
        let list = home
        guard let s = list.filter({ $0.x < $0.maxX - 90 }).randomElement() ?? list.first else { return }
        let f = list.filter { $0 !== s }.min { abs($0.x - s.x) < abs($1.x - s.x) }
        for e in [s, f].compactMap({ $0 }) { e.controlled = true; e.faceTo = nil }
        if let message { say(message, by: s, hold: 7) }
        activity = .comfort(Comfort(sad: s, friend: f))
    }

    func endComfort(_ c: Comfort) {
        c.friend?.sharesUmbrella = false
        release([c.sad, c.friend].compactMap { $0 })
        c.sad.faceTo = nil; c.friend?.faceTo = nil
        cloudWanted = false
        activity = .none
        idleFor = 0
    }

    func stepComfort(_ c: inout Comfort, _ dt: Double) {
        c.time += dt
        let first = !c.entered, s = c.sad
        c.entered = true
        func go(_ n: Int) { c.stage = n; c.time = 0; c.entered = false }
        if c.time > 14 { return endComfort(c) }
        switch c.stage {
        case 0:
            if first { s.perform(.sulk); cloudWanted = true; cloudX = s.x }
            guard let f = c.friend else { if c.time > 4 { go(3) }; break }
            if c.time > 1.2 && c.time - dt <= 1.2 { send(f, s.x + 52, .run) }
            if c.time > 1.3 && f.goal == nil { go(1) }
        case 1:
            if first { c.friend?.faceTo = s.x; c.friend?.sharesUmbrella = true }
            if c.time > 1.3 { s.faceTo = c.friend?.x; go(2) }
        case 2:
            if first { c.friend?.perform(.pat) }
            if c.time > 1.2 && c.time - dt <= 1.2 { emote(s.x + 4, 84, 0); cloudWanted = false }
            if c.time > 2.5 { go(3) }
        default:
            if first { cloudWanted = false; c.friend?.sharesUmbrella = false; s.perform(.wave); c.friend?.perform(.cheer) }
            if c.time > 2 { return endComfort(c) }
        }
        activity = .comfort(c)
    }

    func updateCloud(_ dt: Double) {
        cloudShown = mix(cloudShown, cloudWanted ? 1 : 0, 1 - exp(-4 * dt))
        cloud.opacity = Float(cloudShown < 0.01 ? 0 : cloudShown)
        let y = footY(cloudX) + 108
        cloud.position = CGPoint(x: cloudX * k + sin(clock * 1.3) * 2, y: y + (1 - cloudShown) * 14)
        for (i, d) in drops.enumerated() {
            let t = (clock * 1.5 + Double(i) * 0.37).truncatingRemainder(dividingBy: 1)
            d.position = CGPoint(x: cloudX * k + Double(i) * 6 - 18, y: y - 10 - t * 95)
            d.opacity = cloudShown > 0.6 ? Float((1 - t) * cloudShown) : 0
        }
    }

    // MARK: Snow worker

    struct Shift { let who: Actor, dir: Double, heap = CAShapeLayer(); var stage = 0, time = 0.0, load = 0.0, swept = 0.0 }
    var shift: Shift?
    var nextShift = 20.0
    var workerVisits = true
    var onSweep: (Double) -> Void = { _ in }
    var snowFullness: () -> Double = { 0 }

    func callWorker() {
        guard shift == nil, weather == .snow, ground.isDock else { return }
        let a = Actor(.worker, scale: scale), dir = Bool.random() ? 1.0 : -1.0
        a.layer.contentsScale = scale
        a.layer.anchorPoint = CGPoint(x: ElfRenderer.origin.x / ElfRenderer.size.width, y: ElfRenderer.origin.y / ElfRenderer.size.height)
        a.layer.bounds = CGRect(x: 0, y: 0, width: ElfRenderer.size.width * k, height: ElfRenderer.size.height * k)
        a.shadow.contents = shadowImage; a.shadow.bounds = CGRect(x: 0, y: 0, width: 36, height: 8); a.shadow.zPosition = 1
        a.layer.zPosition = 13; a.layer.opacity = 0; a.shadow.opacity = 0
        a.elf.weather = weather; a.elf.controlled = true
        limit(a.elf)
        a.elf.place(at: dir > 0 ? a.elf.minX + 26 : a.elf.maxX - 26)
        a.elf.faceTo = a.elf.x + dir * 100
        a.elf.perform(.wave)
        let s = Shift(who: a, dir: dir)
        s.heap.fillColor = CGColor(srgbRed: 0.97, green: 0.985, blue: 1, alpha: 1)
        s.heap.strokeColor = CGColor(srgbRed: 0.62, green: 0.74, blue: 0.9, alpha: 0.9); s.heap.lineWidth = 0.8; s.heap.contentsScale = scale
        s.heap.zPosition = 13.5
        layer.addSublayer(a.shadow); layer.addSublayer(a.layer); layer.addSublayer(s.heap)
        shift = s
    }

    func endShift() {
        guard let s = shift else { return }
        s.who.layer.removeFromSuperlayer(); s.who.shadow.removeFromSuperlayer(); s.heap.removeFromSuperlayer()
        shift = nil
        nextShift = .random(in: 300...540)
    }

    func updateWorker(_ dt: Double) {
        guard var s = shift else {
            if workerVisits, weather == .snow, snowFullness() > 0.6 { nextShift -= dt; if nextShift < 0 { callWorker() } }
            return
        }
        guard weather == .snow, ground.isDock else { return endShift() }
        let a = s.who, e = a.elf, n = max(1, Int((dt * 120).rounded(.up)))
        limit(e)
        for _ in 0..<n { e.update(dt: dt / Double(n)) }
        s.time += dt
        var fade = 1.0
        switch s.stage {
        case 0: // hello
            fade = min(1, s.time / 0.6)
            if s.time > 2.2 { s.stage = 1; s.time = 0; e.faceTo = nil; send(e, s.dir > 0 ? e.maxX : e.minX, .push) }
        case 1: // push the snow along
            let blade = (e.x + s.dir * 36) * k
            if e.pose.push > 0.8 {
                let depth = snowHeight(blade + s.dir * 24)
                s.load = min(1, s.load + max(0, depth - 0.7) * dt * 0.011)
                onSweep(blade); onSweep(blade - s.dir * 8); if s.swept == 0 { for q in 0..<8 { onSweep(blade - s.dir * Double(q) * 8) } }
                s.swept += dt
                if depth > 2, Double.random(in: 0...1) < dt * 7 { burst(e.x + s.dir * 42, 6, 1, push: s.dir * 45) }
            }
            if e.goal == nil, e.action != .push {
                s.stage = 2; s.time = 0
                burst(e.x + s.dir * 40, 8, 18, push: s.dir * 90) // over the edge
                for q in 0..<8 { onSweep(blade + s.dir * Double(q) * 6) }
                e.faceTo = e.x - s.dir * 100
                e.perform(.cheer)
            }
        case 2: // job done
            s.load = max(0, s.load - dt * 2.5)
            if s.time > 2.4, e.action != .wave { e.perform(.wave) }
            if s.time > 4.6 { s.stage = 3; s.time = 0 }
        default:
            fade = 1 - s.time / 0.7
            if fade <= 0 { return endShift() }
        }
        a.sinceDraw += dt
        if a.sinceDraw > 0.038 { a.sinceDraw = 0; a.layer.contents = a.renderer.render(e) }
        let y = footY(e.x), sq = max(-0.22, min(0.22, e.squash))
        a.layer.position = CGPoint(x: e.x * k, y: y + e.height * k)
        a.layer.setAffineTransform(CGAffineTransform(scaleX: 1 - sq * 0.6, y: 1 + sq))
        a.layer.opacity = Float(fade); a.shadow.opacity = Float(fade); a.shadow.position = CGPoint(x: e.x * k, y: y)
        // The heap in front of the shovel grows with the snow it has picked up
        let r = (4 + 17 * s.load) * (s.load > 0.01 ? 1 : 0), p = CGMutablePath(), bump = sin(e.phase * 4 * .pi) * 0.6
        if r > 0 {
            p.move(to: CGPoint(x: -r * 0.7, y: -2)); p.addCurve(to: CGPoint(x: r * 0.1, y: r * 0.95 + bump), control1: CGPoint(x: -r * 0.8, y: r * 0.5), control2: CGPoint(x: -r * 0.35, y: r))
            p.addCurve(to: CGPoint(x: r * 1.35, y: -2), control1: CGPoint(x: r * 0.55, y: r * 0.9), control2: CGPoint(x: r * 0.75, y: r * 0.15)); p.closeSubpath()
        }
        s.heap.path = p
        s.heap.setAffineTransform(CGAffineTransform(scaleX: s.dir, y: 1))
        s.heap.position = CGPoint(x: (e.x + s.dir * 40) * k, y: ground.y + 1)
        shift = s
    }

    // MARK: Speech bubble

    func say(_ text: String, by who: Elf?, hold: Double) {
        bubble?.layer.removeFromSuperlayer()
        let l = CALayer(), str = NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: 12, weight: .medium), .foregroundColor: NSColor(srgbRed: 0.2, green: 0.22, blue: 0.3, alpha: 1)])
        let t = str.size(), w = ceil(t.width) + 22, h = ceil(t.height) + 17
        let ctx = CGContext(data: nil, width: Int(w * scale), height: Int(h * scale), bitsPerComponent: 8, bytesPerRow: 0, space: Palette.space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.scaleBy(x: scale, y: scale)
        let p = CGMutablePath(), r = CGRect(x: 1, y: 7, width: w - 2, height: h - 8)
        p.addRoundedRect(in: r, cornerWidth: 10, cornerHeight: 10)
        let tail = CGMutablePath()
        tail.move(to: CGPoint(x: w / 2 - 5, y: 7.6)); tail.addLine(to: CGPoint(x: w / 2, y: 1)); tail.addLine(to: CGPoint(x: w / 2 + 5, y: 7.6)); tail.closeSubpath()
        let shape = p.union(tail)
        ctx.addPath(shape); ctx.setFillColor(rgb(0xFFFFFF, 0.96)); ctx.fillPath()
        ctx.addPath(shape); ctx.setStrokeColor(rgb(0x6C7A99, 0.45)); ctx.setLineWidth(0.8); ctx.strokePath()
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        str.draw(at: NSPoint(x: 11, y: 11))
        NSGraphicsContext.restoreGraphicsState()
        l.contents = ctx.makeImage()
        l.bounds = CGRect(x: 0, y: 0, width: w, height: h); l.anchorPoint = CGPoint(x: 0.5, y: 0); l.zPosition = 20
        layer.addSublayer(l)
        bubble = (l, who, 0, hold)
    }

    func clearBubble() { bubble?.layer.removeFromSuperlayer(); bubble = nil }

    func updateBubble(_ dt: Double) {
        guard var b = bubble else { return }
        b.age += dt
        bubble = b
        let half = b.layer.bounds.width / 2, mid = b.who.map { $0.x * k } ?? (ground.minX + ground.maxX) / 2
        let top = cloudShown > 0.1 ? 128.0 : 88
        let s = min(1, b.age * 7) * (1 + 0.25 * exp(-b.age * 6) * sin(b.age * 20))
        b.layer.position = CGPoint(x: min(max(mid, ground.minX + half), ground.maxX - half), y: stand(b.who?.perch, mid / k) + top + (b.who?.height ?? 0) * k * 0.6)
        b.layer.setAffineTransform(CGAffineTransform(scaleX: s, y: s))
        b.layer.opacity = Float(max(0, min(1, (b.hold - b.age) * 3)))
        b.layer.isHidden = b.who.map { isCovered($0.perch, $0.x) } ?? false
        if b.age > b.hold { b.layer.removeFromSuperlayer(); bubble = nil }
    }

    // MARK: Playing with pets

    /// An idle owner sometimes pets their pet, or throws a ball for the puppy
    func care() -> Bool {
        careIn = 4
        let free: Set<Elf.Action> = [.walk, .idle, .wave]
        guard let p = pets.map(\.pet).shuffled().first(where: { p in near(p) && free.contains(owner(of: p)!.action) && abs(owner(of: p)!.x - p.x) < 70 }) else { return false }
        begin(p, fetch: p.kind == .dog && !weather.isWet && Bool.random())
        return true
    }

    /// The pet and its owner are in the same place and free
    func near(_ p: Pet) -> Bool {
        guard let o = owner(of: p), let a = pets.first(where: { $0.pet === p }) else { return false }
        return a.perch == o.perch && present.contains { $0 === o } && !p.controlled && p.height == 0
    }

    /// Triggered from the menu
    func startCare(_ kind: PetKind?, fetch: Bool) {
        guard let p = pets.map(\.pet).filter({ (kind == nil || $0.kind == kind) && near($0) }).randomElement() else { return }
        cancelActivity()
        begin(p, fetch: fetch)
    }

    func begin(_ p: Pet, fetch: Bool) {
        let o = owner(of: p)!
        o.controlled = true; p.controlled = true; o.faceTo = nil
        activity = .care(Care(owner: o, pet: p, fetch: fetch))
    }

    func endCare(_ c: Care) {
        release([c.owner])
        c.owner.faceTo = nil; c.owner.toy = false
        c.pet.controlled = false; c.pet.goal = nil; c.pet.faceTo = nil; c.pet.carrying = false
        toyLayer.isHidden = true
        careIn = .random(in: 22...45)
        activity = .none
    }

    /// Petting: 0 pet comes over → 3 pet it. Fetch: 0 get ready → 1 throw, puppy chases → 2 bring it back → 3 pet it
    func stepCare(_ c: inout Care, _ dt: Double) {
        c.time += dt
        let first = !c.entered, o = c.owner, p = c.pet
        c.entered = true
        func go(_ n: Int) { c.stage = n; c.time = 0; c.entered = false }
        if c.time > 14 { return endCare(c) }
        let away = o.x < (o.minX + o.maxX) / 2 ? 1.0 : -1.0 // throw towards the roomier side
        switch c.stage {
        case 0:
            if first {
                o.perform(.idle)
                let s = c.fetch ? away : (p.x >= o.x ? 1.0 : -1.0)
                p.goal = min(max(o.x + s * 33, p.minX + 8), p.maxX - 8)
            }
            o.faceTo = p.x
            if p.goal == nil { p.faceTo = o.x; if c.time > 0.4 { go(c.fetch ? 1 : 3) } }
        case 1:
            if first {
                let to = min(max(o.x + away * .random(in: 130...210), o.minX + 24), o.maxX - 24)
                p.perform(.stretch) // play bow, ready to chase
                o.faceTo = to; o.toy = true
                o.onThrow = { [unowned self, unowned o] in
                    toyX = o.x + away * 15; toyY = 52
                    toyVX = (to - toyX) / 1.05; toyVY = 150
                    toyLayer.isHidden = false
                }
                o.perform(.throwBall)
            }
            guard !toyLayer.isHidden else { break }
            toyVY -= 420 * dt; toyX += toyVX * dt; toyY += toyVY * dt
            if toyY < 3 { toyY = 3; toyVY = abs(toyVY) * 0.45; toyVX *= 0.55; if toyVY < 12 { toyVY = 0; toyVX *= exp(-6 * dt) } }
            toyX = min(max(toyX, o.minX + 12), o.maxX - 12)
            p.faceTo = nil
            p.goal = toyX - (toyX > p.x ? 9 : -9)
            if abs(toyX - p.x) < 14 && toyY < 7 && abs(toyVX) < 30 { toyLayer.isHidden = true; p.carrying = true; o.toy = false; go(2) }
        case 2:
            if first { p.goal = o.x + (p.x > o.x ? 33 : -33) }
            o.faceTo = p.x
            if p.goal == nil { go(3) }
        default:
            if first { p.faceTo = o.x; o.faceTo = p.x; p.perform(.happy); o.perform(.petting) }
            if c.time > 0.7 { p.carrying = false }
            if c.time >= 0.8 && c.time - dt < 0.8 { emote(p.x, 46, 0, perch: o.perch); emote(p.x + 8, 38, 0, perch: o.perch) }
            if c.time > 2.6 { return endCare(c) }
        }
        toyLayer.position = CGPoint(x: toyX * k, y: stand(o.perch, toyX) + toyY * k)
        activity = .care(c)
    }

    // MARK: Greetings

    /// Triggered when two idle characters come close
    func meet() -> Bool {
        let free: Set<Elf.Action> = [.walk, .idle, .run, .wave]
        let list = present
        for i in list.indices { for j in list.indices where j > i && list[i].perch == list[j].perch {
            let a = list[i], b = list[j], gap = abs(a.x - b.x)
            guard gap > 34, gap < 84, free.contains(a.action), free.contains(b.action), a.height == 0, b.height == 0, !a.controlled, !b.controlled else { continue }
            let pair: Set = [a.species, b.species]
            guard clock - (metAt[pair] ?? -100) > 30 else { continue }
            metAt[pair] = clock
            if Double.random(in: 0...1) < 0.75 { greet(a, b, nil); return true }
        } }
        return false
    }

    /// Triggered from the menu: the two closest characters greet each other
    func startGreet(_ kind: Elf.Action? = nil) {
        guard home.count > 1 else { return }
        cancelActivity()
        let list = home.sorted { $0.x < $1.x }
        let i = (0..<(list.count - 1)).min { list[$0 + 1].x - list[$0].x < list[$1 + 1].x - list[$1].x }!
        greet(list[i], list[i + 1], kind)
    }

    func greet(_ p: Elf, _ q: Elf, _ kind: Elf.Action?) {
        let (a, b) = p.x <= q.x ? (p, q) : (q, p)
        metAt[[a.species, b.species]] = clock
        // No free hand under an umbrella, so only wave and bow
        let how: Elf.Action = weather.isWet ? .bow : kind ?? [.shake, .shake, .highFive, .hug, .bow].randomElement()!
        for e in [a, b] { e.controlled = true; e.faceTo = nil }
        activity = .greet(Greet(a: a, b: b, kind: how))
    }

    /// 0 take places → 1 wave → 2 step closer → 3 handshake / high five / hug / bow → 4 say goodbye
    func stepGreet(_ g: inout Greet, _ dt: Double) {
        g.time += dt
        let first = !g.entered, a = g.a, b = g.b
        g.entered = true
        func go(_ n: Int) { g.stage = n; g.time = 0; g.entered = false }
        func stand(_ apart: Double) {
            let mid = min(max((a.x + b.x) / 2, a.minX + apart / 2 + 30), a.maxX - apart / 2 - 30)
            send(a, mid - apart / 2, .walk); send(b, mid + apart / 2, .walk)
        }
        let ready = a.goal == nil && b.goal == nil
        func face() { a.faceTo = b.x; b.faceTo = a.x }
        if g.time > 12 { release([a, b]); a.faceTo = nil; b.faceTo = nil; activity = .none; return }
        switch g.stage {
        case 0:
            if first { stand(max(62, min(80, b.x - a.x))) } else if ready { go(1) }
        case 1:
            face()
            if first { a.perform(.wave) }
            if g.time > 0.35 && b.action != .wave { b.perform(.wave) } // the other one answers slightly later
            if g.time > 1.6 { go(2) }
        case 2:
            if first { stand(g.kind == .hug ? 38 : g.kind == .bow ? 70 : 54) }
            else if ready && g.time > 0.3 { face(); if g.time > 0.55 { go(3) } }
        case 3:
            face()
            if first { a.perform(g.kind); b.perform(g.kind) }
            let mid = (a.x + b.x) / 2, pop = g.kind == .highFive ? 0.46 : 0.7
            if g.time >= pop && g.time - dt < pop {
                if g.kind == .highFive { for d in [-12.0, 0, 12] { emote(mid + d, 62 - abs(d) * 0.3, 1, perch: a.perch) } }
                else if g.kind != .bow { emote(mid, 82, 0, perch: a.perch); emote(mid + 9, 74, 0, perch: a.perch) }
            }
            if g.time > (g.kind == .highFive ? 1.3 : g.kind == .bow ? 1.5 : 2.1) { go(4) }
        default:
            if first { a.perform(.wave); b.perform(.wave) }
            if g.time > 1.1 {
                release([a, b]); a.faceTo = nil; b.faceTo = nil
                send(a, a.x - .random(in: 90...220), .walk); send(b, b.x + .random(in: 90...220), .walk)
                activity = .none // don't reset idleFor, or constant greetings would crowd out snowball fights
                return
            }
        }
        activity = .greet(g)
    }

    func emote(_ x: Double, _ y: Double, _ kind: Int, perch: Int? = nil) {
        let l = CALayer()
        l.contents = emoteImages[kind]
        l.bounds = CGRect(x: 0, y: 0, width: 13, height: 13)
        l.zPosition = 15
        l.opacity = 0
        layer.addSublayer(l)
        emotes.append(Emote(layer: l, x: x, y: y, perch: perch))
    }

    func updateEmotes(_ dt: Double) {
        for i in emotes.indices {
            emotes[i].age += dt
            emotes[i].y += 15 * dt
            let e = emotes[i], s = min(1, e.age * 6) * (1 + 0.3 * exp(-e.age * 5) * sin(e.age * 18))
            e.layer.position = CGPoint(x: (e.x + sin(e.age * 3 + e.phase) * 2.5) * k, y: stand(e.perch, e.x) + e.y * k)
            e.layer.setAffineTransform(CGAffineTransform(scaleX: s, y: s))
            e.layer.opacity = Float(max(0, min(1, (1.7 - e.age) * 2)))
            if let p = e.perch, ledge(p) == nil { emotes[i].age = 2 }
            e.layer.isHidden = isCovered(e.perch, e.x)
            if emotes[i].age > 1.7 { e.layer.removeFromSuperlayer() }
        }
        emotes.removeAll { $0.age > 1.7 }
    }

    // MARK: Snowball fight

    /// Prefer characters that are up already over those having a rest
    func awakeFirst() -> [Elf] { let e = home.shuffled(); return e.filter { !$0.isResting } + e.filter(\.isResting) }

    func startFight() {
        guard weather == .snow, home.count > 1 else { return }
        cancelActivity()
        let pair = awakeFirst().prefix(2).sorted { $0.x < $1.x }
        let a = pair[0], b = pair[1]
        let half = min(Double.random(in: 65...100), (a.maxX - a.minX) / 2 - 40)
        let mid = min(max((a.x + b.x) / 2, a.minX + half + 32), a.maxX - half - 32)
        for (e, x) in [(a, mid - half), (b, mid + half)] { e.controlled = true; send(e, x, .run) }
        activity = .fight(Fight(a: a, b: b))
    }

    func stepFight(_ f: inout Fight, _ dt: Double) {
        f.time += dt
        if f.time > 60 { return cancelActivity() }
        if !f.started {
            if f.a.goal == nil && f.b.goal == nil {
                f.started = true
                f.a.faceTo = f.b.x; f.b.faceTo = f.a.x
                f.wait = 0.5
                // The others stop to watch
                for o in home where o !== f.a && o !== f.b && Bool.random() { o.faceTo = (f.a.x + f.b.x) / 2; o.perform(.cheer) }
            }
        } else if f.rounds > 0 {
            f.wait -= dt
            if f.wait <= 0 {
                let (from, to) = f.turn == 0 ? (f.a, f.b) : (f.b, f.a)
                if [.idle, .cheer].contains(from.action) && from.height == 0 {
                    from.faceTo = to.x
                    from.onThrow = { [unowned self, unowned from, unowned to] in launch(from, to) }
                    from.perform(.throwBall)
                    f.rounds -= 1
                    // Usually take turns, occasionally throw twice in a row
                    if Double.random(in: 0...1) < 0.8 { f.turn = 1 - f.turn }
                    f.wait = .random(in: 0.75...1.7)
                }
            }
        } else {
            f.ending += dt
            if f.ending > 2 && f.ending - dt <= 2 { f.a.perform(.cheer); f.b.perform(Bool.random() ? .cheer : .wave) }
            if f.ending > 4.4 { f.a.faceTo = nil; f.b.faceTo = nil; release([f.a, f.b]); return finish() }
        }
        activity = .fight(f)
    }

    func launch(_ from: Elf, _ to: Elf) {
        let l = CALayer()
        l.contents = ballImage
        l.bounds = CGRect(x: 0, y: 0, width: 10, height: 10)
        l.zPosition = 9
        layer.addSublayer(l)
        let dir = to.x > from.x ? 1.0 : -1.0
        let x = from.x + dir * 16, y = from.height + 52
        let t = abs(to.x - x) / .random(in: 190...230)
        let aim = Double.random(in: 38...60)
        balls.append(Ball(layer: l, x: x, y: y, vx: (to.x - x) / t, vy: (aim - y) / t + 0.5 * 420 * t, target: to))
        // The target may jump or duck out of the way
        let r = Double.random(in: 0...1)
        if to.action == .idle {
            if r < 0.2 { dodge = (to, .jump, max(0, t - 0.42)) } else if r < 0.4 { dodge = (to, .duck, max(0, t - 0.3)) }
        }
    }

    func updateBalls(_ dt: Double) {
        if let d = dodge {
            dodge?.wait -= dt
            if d.wait <= 0 {
                if d.who.controlled && d.who.action == .idle { d.who.perform(d.how) }
                dodge = nil
            }
        }
        balls.removeAll { b0 in b0.layer.superlayer == nil }
        for i in balls.indices {
            balls[i].vy -= 420 * dt
            balls[i].x += balls[i].vx * dt
            balls[i].y += balls[i].vy * dt
            let b = balls[i]
            b.layer.position = CGPoint(x: b.x * k, y: footY(b.x) + b.y * k)
            b.layer.setAffineTransform(CGAffineTransform(rotationAngle: b.x * 0.08))
            if let t = b.target, abs(b.x - t.x) < 11 {
                let tall = t.action == .duck ? 36.0 : 72
                if b.y > t.height + 6 && b.y < t.height + tall {
                    burst(b.x, b.y, 14, push: b.vx * 0.12)
                    if b.y > t.height + 40 { t.snowed = 1.8 }
                    if t.height == 0 && t.action != .throwBall { t.perform(.hit) }
                    b.layer.removeFromSuperlayer()
                    continue
                }
            }
            if b.y < 0 { burst(b.x, 1, 9, push: b.vx * 0.1); onDeposit(b.x * k); b.layer.removeFromSuperlayer() }
            if b.x * k < -50 || b.x * k > ground.maxX + 200 { b.layer.removeFromSuperlayer() }
        }
        for i in bits.indices where bits[i].life > 0 {
            bits[i].life -= dt
            bits[i].vy -= 330 * dt
            bits[i].x += bits[i].vx * dt; bits[i].y += bits[i].vy * dt
            let l = bits[i].layer
            l.position = CGPoint(x: bits[i].x * k, y: footY(bits[i].x) + bits[i].y * k)
            l.opacity = Float(min(1, bits[i].life * 3))
            if bits[i].life <= 0 || bits[i].y < 0 { bits[i].life = 0; l.isHidden = true }
        }
    }

    func burst(_ x: Double, _ y: Double, _ n: Int, push: Double = 0, water: Bool = false) {
        for _ in 0..<n {
            let i = nextBit
            nextBit = (nextBit + 1) % bits.count
            let d = Double.random(in: 1.5...5)
            bits[i].x = x; bits[i].y = y
            bits[i].vx = push + .random(in: -65...65); bits[i].vy = .random(in: 10...110); bits[i].life = .random(in: 0.4...0.8)
            bits[i].layer.bounds = CGRect(x: 0, y: 0, width: d, height: d)
            bits[i].layer.contents = water ? dropImage : ballImage
            bits[i].layer.isHidden = false
        }
    }

    // MARK: Building a snowman

    func startBuild() {
        guard weather == .snow, !home.isEmpty else { return }
        cancelActivity()
        snowman?.canvas.layer.removeFromSuperlayer()
        let crew = Array(awakeFirst().prefix(2))
        let e = crew[0]
        let site = min(max(e.x + .random(in: -120...120), e.minX + 150), max(e.maxX - 150, e.minX + 151))
        let s = Snowman(x: site, scale: scale)
        s.canvas.layer.zPosition = 2
        layer.addSublayer(s.canvas.layer)
        snowman = s
        crew.forEach { $0.controlled = true }
        if crew.count > 1 { send(crew[1], site + 105, .walk) }
        activity = .build(Build(crew: crew))
    }

    /// 0 take places → 1 roll the base → 2 take places → 3 roll the body → 4 lift it → 5 make the head → 6 decorate → 7 celebrate
    func stepBuild(_ b: inout Build, _ dt: Double) {
        guard let s = snowman else { return cancelActivity() }
        b.time += dt
        if b.time > 45 { return cancelActivity() }
        let a = b.crew[0], c = b.crew.last!
        let first = !b.entered
        b.entered = true
        func go(_ n: Int) { b.stage = n; b.time = 0; b.entered = false }
        /// Push an ever-growing snowball towards the snowman
        func roll(_ e: Elf, side: Double, to r: Double, stop: Double) -> Bool {
            if first { send(e, s.x + side * (stop + r + 9), .push); rollR = 3.5; rollAngle = 0; rolling.layer.isHidden = false }
            let old = rollX
            rollX = first ? e.x - side * 13 : e.x - side * (rollR + 9)
            if !first {
                let moved = abs(rollX - old)
                rollAngle += (rollX - old) / max(rollR, 3)
                rollR = min(r, rollR + moved * r / 62)
            }
            rollY = 0
            return e.goal == nil && !first
        }
        switch b.stage {
        case 0:
            if first { send(a, s.x - 115, .run) }
            if a.goal == nil { go(1) }
        case 1:
            c.faceTo = s.x
            if roll(a, side: -1, to: Snowman.radii[0], stop: 0) {
                rolling.layer.isHidden = true; s.balls = 1; burst(s.x, 4, 6); a.faceTo = s.x
                go(2)
            }
        case 2:
            if first { send(c, s.x + 115, .run) }
            if c.goal == nil && b.time > 0.3 { go(3) }
        case 3:
            if roll(c, side: 1, to: Snowman.radii[1], stop: 18) { c.faceTo = s.x; go(4) }
        case 4: // lift it onto the base along an arc
            if first { c.perform(.cheer); rollAngle = 0 }
            let t = min(1, b.time / 0.6), from = s.x + 18
            rollX = mix(from + 9, s.x, t)
            rollY = mix(0, Snowman.center(1) - Snowman.radii[1], t) + sin(t * .pi) * 12
            if t >= 1 { rolling.layer.isHidden = true; s.balls = 2; burst(s.x, 31, 6); go(5) }
        case 5:
            if first { a.faceTo = s.x; send(a, s.x - 42, .walk) }
            if a.goal == nil && a.action == .idle && rolling.layer.isHidden { a.faceTo = s.x; a.perform(.scoop); b.time = 0 }
            if a.action == .scoop && b.time > 0.6 { rollR = Snowman.radii[2]; rollX = a.x + 13; rollY = 0; rolling.layer.isHidden = false }
            if !rolling.layer.isHidden && b.time > 0.9 {
                let t = min(1, (b.time - 0.9) / 0.6)
                rollX = mix(a.x + 13, s.x, t)
                rollY = mix(0, Snowman.center(2) - Snowman.radii[2], t) + sin(t * .pi) * 16
                if t >= 1 { rolling.layer.isHidden = true; s.balls = 3; burst(s.x, 55, 6); go(6) }
            }
        case 6:
            for i in 0..<4 {
                let order = [1, 2, 3, 0][i], begin = 0.4 + Double(i) * 0.7
                if b.time > begin {
                    if s.parts[order] == 0 { (i % 2 == 0 ? a : c).perform(.reach) }
                    s.parts[order] = min(1, s.parts[order] + dt * 4)
                }
            }
            if b.time > 3.6 { go(7) }
        default:
            if first {
                for o in home { o.faceTo = s.x; o.perform(Bool.random() ? .cheer : .dance) }
            }
            if b.time > 3 { release(b.crew); return finish() }
        }
        activity = .build(b)
    }

    func updateSnowman(_ dt: Double) {
        if !rolling.layer.isHidden {
            rolling.draw { drawSnowball($0, at: CGPoint(x: 0, y: rollR + 0.5), radius: rollR, roll: rollAngle) }
            rolling.layer.position = CGPoint(x: rollX * k, y: footY(rollX) + rollY * k)
        }
        guard let s = snowman else { return }
        if !isBusy {
            s.life -= dt
            if weather != .snow { s.life = min(s.life, 0) }
            if s.life <= 0 { s.melt += dt / (weather.isWet ? 14 : 30) }
            if s.melt >= 1 { s.canvas.layer.removeFromSuperlayer(); snowman = nil; return }
        }
        s.render()
        s.canvas.layer.position = CGPoint(x: s.x * k, y: footY(s.x) - 1)
    }
}
