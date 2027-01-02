import CoreGraphics
import Foundation

struct Vec {
    var x = 0.0, y = 0.0
    static func + (a: Vec, b: Vec) -> Vec { Vec(x: a.x + b.x, y: a.y + b.y) }
    static func - (a: Vec, b: Vec) -> Vec { Vec(x: a.x - b.x, y: a.y - b.y) }
    static func * (a: Vec, k: Double) -> Vec { Vec(x: a.x * k, y: a.y * k) }
    var length: Double { (x * x + y * y).squareRoot() }
    var cg: CGPoint { CGPoint(x: x, y: y) }
}

func mix(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }
func mix(_ a: Vec, _ b: Vec, _ t: Double) -> Vec { a + (b - a) * t }

/// Pose parameters. Actions only change targets that are then followed by springs, so nothing ever cuts abruptly.
struct Pose {
    var yaw = 0.0        // -1 faces left, 0 faces front, 1 faces right
    var gait = 0.0       // stride amplitude
    var run = 0.0        // 0 walk, 1 run
    var sit = 0.0
    var crouch = 0.0
    var lean = 0.0
    var headTilt = 0.0
    var pitch = 0.0      // positive looks up
    var lookX = 0.0
    var eyeOpen = 1.0
    var happy = 0.0      // smiling eyes
    var mouth = 0.0
    var wave = 0.0
    var reach = 0.0      // reaching out to catch snow
    var umbrella = 0.0
    var scarf = 0.0
    var air = 0.0
    var throwing = 0.0   // weight of the throwing arm
    var swing = 0.0      // -1 wind-up, 1 release
    var scoop = 0.0
    var push = 0.0
    var cheer = 0.0
    var flinch = 0.0
    var slide = 0.0
    var contact = 0.0    // front hand reaches for the shared contact point
    var hug = 0.0
    var sad = 0.0

    var stretch = 0.0    // arms up, a good long stretch
    var brow = 0.0       // hand above the eyes, looking into the distance
    var gaze = 0.0       // head turned further than the body, added to yaw
    var gripL = 0.0      // hands going to a particular place, see Elf.hold
    var gripR = 0.0
    var down = 0.0       // sitting on the ground with the legs stretched out
    var skid = 0.0       // feet slipping away forwards
    var lamp = 0.0       // carrying a lantern
    var shade = 0.0      // sunglasses on the nose rather than on the forehead

    /// One spring per parameter (frequency, damping ratio). Movements gather speed, slow down and settle with a slight
    /// overshoot; small quick parts such as eyes lead, heavy ones such as the torso follow.
    private static let springs: [(WritableKeyPath<Pose, Double>, Double, Double)] = [
        (\.yaw, 11, 0.85), (\.gait, 13, 1), (\.run, 8, 1), (\.sit, 9, 0.72), (\.crouch, 20, 0.72), (\.lean, 10, 0.62), (\.headTilt, 8, 0.6),
        (\.pitch, 9, 0.75), (\.lookX, 22, 1), (\.eyeOpen, 42, 1), (\.happy, 17, 1), (\.mouth, 17, 0.9), (\.wave, 12, 0.8), (\.reach, 8, 0.8),
        (\.umbrella, 7.5, 0.85), (\.scarf, 5, 1), (\.air, 19, 0.9), (\.throwing, 18, 1), (\.swing, 30, 0.8), (\.scoop, 13, 0.85), (\.push, 11, 0.95),
        (\.cheer, 13, 0.65), (\.flinch, 22, 0.8), (\.slide, 9, 0.95), (\.contact, 15, 0.9), (\.hug, 10, 0.9), (\.sad, 8, 1), (\.stretch, 7, 0.85), (\.brow, 10, 0.85),
        (\.gaze, 14, 0.85), (\.gripL, 13, 0.85), (\.gripR, 13, 0.85), (\.down, 17, 0.75), (\.skid, 24, 0.7), (\.lamp, 8, 0.9), (\.shade, 12, 0.8),
    ]
    mutating func spring(to t: Pose, velocity v: inout Pose, _ dt: Double) {
        for (key, w, z) in Self.springs {
            v[keyPath: key] += (w * w * (t[keyPath: key] - self[keyPath: key]) - 2 * z * w * v[keyPath: key]) * dt
            self[keyPath: key] += v[keyPath: key] * dt
        }
    }
}

/// Spring chain: hat tip, scarf tail
struct Chain {
    var p: [Vec], v: [Vec]
    let len: [Double]
    init(_ len: [Double]) {
        self.len = len
        p = Array(repeating: Vec(), count: len.count + 1); v = p
    }
    mutating func reset(root: Vec, rest: [Vec]) {
        p[0] = root
        for i in len.indices { p[i + 1] = p[i] + rest[i] * len[i]; v[i + 1] = Vec() }
    }
    mutating func step(root: Vec, rest: [Vec], stiffness: Double, damping: Double, dt: Double) {
        p[0] = root
        for i in 1..<p.count {
            let target = p[i - 1] + rest[i - 1] * len[i - 1]
            v[i] = (v[i] + (target - p[i]) * (stiffness * dt)) * exp(-damping * dt)
            let before = p[i]
            var q = p[i] + v[i] * dt
            let d = q - p[i - 1]
            let l = max(d.length, 0.001)
            if l > len[i - 1] * 1.12 || l < len[i - 1] * 0.8 {
                q = p[i - 1] + d * (min(max(l, len[i - 1] * 0.8), len[i - 1] * 1.12) / l)
                v[i] = (q - before) * (1 / dt)
            }
            p[i] = q
        }
    }
}

/// Behaviour and motion. Lengths are in "elf units"; multiply by scale for screen points.
final class Elf {
    enum Action: CaseIterable {
        case idle, walk, run, jump, sit, wave, reach, nap
        case dance, cheer, slide                 // solo
        case scoop, throwBall, hit, duck, push   // snowball fight, snowman
        case shake, highFive, hug, bow           // greetings
        case petting                             // petting a pet
        case sulk, pat                           // sulking, comforting pat
        case stretch, peek                       // little things people do while standing around
        case slip, trip, wobble, dust, lend      // losing one's footing, and afterwards
        case pant, yawn, scratch, think          // being human
        case shiver, sneeze, wipe, fan, brace, stomp, point // weather
        case water, sniff, blow                  // spring
        case hold, float                         // filling balloons, flying with them
        case fall                                // the window under their feet is gone
    }
    let species: Species
    init(_ s: Species = .elf) {
        species = s
        switch s {
        case .penguin: tempo = 0.8
        case .bear: tempo = 0.84
        case .mushroom: tempo = 0.9
        case .frost, .dragon: tempo = 0.96
        case .deer: tempo = 1.06
        case .fox: tempo = 1.08
        case .bunny: tempo = 1.12
        case .ox, .pig, .snake: tempo = 0.88
        case .horse, .rat, .monkey: tempo = 1.1
        case .tiger, .dog: tempo = 1.05
        case .elf, .worker, .goat, .rooster: tempo = 1
        }
    }
    /// Doesn't pick its own actions while the Director is in charge
    var controlled = false
    /// Destination for walking, running and pushing; stops on arrival
    var goal: Double?
    /// Forced facing direction (towards an opponent or the snowman)
    var faceTo: Double?
    var holding = false
    var sharesUmbrella = false                   // umbrella also covers the neighbour
    var toy = false                              // holding a toy ball rather than a snowball
    var snowed = 0.0
    var onThrow: (() -> Void)?
    /// Window this character is on; nil for the Dock
    var perch: Int?
    /// Velocity of that window while it is being dragged
    var ride = Vec()
    /// Where to come down when falling
    var aim = 0.0
    /// Neighbour to chat with during a rest
    var talkTo: Double?, talking = false
    var onLand: (() -> Void)?
    private var poseV: Pose = { var p = Pose(); p.eyeOpen = 0; return p }()
    /// Walking pace; everyone has their own
    private let tempo: Double
    /// Hands that should go somewhere, and where they are on the way
    var gripTo: [Vec?] = [nil, nil], grip = [Vec(), Vec()]
    /// Favourite way to stand or sit right now: 0 plain, 1...3 see relaxArms
    var habit = 0, habitIn = 5.0
    private var stance = 0.3, pace = 1.0
    /// Out of breath after running, 0...1, and the phase of breathing
    private(set) var effort = 0.0, breath = 0.0
    /// Somebody nearby worth a look; funny if they just fell over
    var watch: (x: Double, funny: Bool)? { didSet { if watch?.funny != true { watched = 0 } } }
    var watched = 0.0
    var onEvent: ((Event) -> Void)?
    /// When they started to get up, and whether somebody is on the way to help
    var upAt: Double?, helpComing = false
    var outfit = Outfit(.none, .elf), dressed = 1.0, changeIn = 0.0
    private var ax = 0.0, footing = 0.0, footingV = 0.0, footingTo = 0.0, footingIn = 1.0
    private var lag = Vec(), lagV = Vec(), bodyY = 0.0, bodyVY = 0.0, lastVX = 0.0
    private var landed = 0.0, opensAt = 0.0, shock = 0.0
    private var contactPoint = Vec(x: 0, y: 30)
    private(set) var actionTime = 0.0
    private(set) var tails = [Chain([9, 9, 9]), Chain([9, 9, 9])]

    static let scale = 0.84
    let scale = Elf.scale
    private(set) var action: Action = .idle
    private(set) var pose = Pose()
    private(set) var x = 0.0            // world position (elf units)
    private(set) var height = 0.0       // height above the ground
    private(set) var squash = 0.0
    private(set) var phase = 0.0
    private(set) var time = Double.random(in: 0...60) // so nobody moves in step
    private(set) var hat = Chain([9, 8, 7])
    private(set) var scarfTail = Chain([5, 5, 5])
    var weather: Weather = .none
    /// Wind blowing towards the right, about 0...1.3
    var gust = 0.0
    private var breeze = 0.0
    var minX = 0.0, maxX = 1000.0
    /// Cursor offset from the head (elf units); the character looks over when it is close
    var cursor: Vec?
    var onStep: ((Double) -> Void)?

    private(set) var vx = 0.0
    var vy = 0.0, squashV = 0.0
    private(set) var dir = 1.0
    private(set) var back = 1.0
    /// Sideways speed while floating
    var drift = 0.0
    var timer = 1.5
    /// Share of the time spent sitting and relaxing
    static let restShare = 0.6
    /// Seconds of rest owed. Activities, greetings and games count too, so the share holds in the long run.
    private var tired = Double.random(in: -6...12), limit = 6.0
    /// Nearest place to sit without covering anyone
    var findSeat: (() -> Double?)?
    var isResting: Bool { action == .sit || action == .nap }
    private var blinkIn = 2.0, blink = 0.0
    private var jumpDelay = 0.0, runningJump = false
    var airborne = false
    private var glance = 0.0, glanceIn = 1.0
    private var lastPlant = [false, false]
    private var started = false

    /// Large movements that need a full redraw rate
    var isLively: Bool { airborne || abs(vx) > 3 || [.jump, .fall, .stretch, .throwBall, .hit, .dance, .cheer, .duck, .wave, .shake, .highFive, .hug, .bow, .petting, .pat, .slip, .trip, .wobble, .dust, .lend, .shiver, .sneeze, .wipe, .fan, .stomp, .pant, .water, .blow, .hold, .float].contains(action) || abs(squash) > 0.02 || ride.length > 20 || poseV.sit.magnitude > 0.3 || poseV.yaw.magnitude > 0.8 }

    func place(at x: Double) { self.x = x; started = false; vx = 0; ax = 0 }

    /// Carried along by the window. Hat, scarf and arms lag behind a little.
    func carry(_ dx: Double, _ dy: Double) {
        x += dx
        goal = goal.map { $0 + dx }; faceTo = faceTo.map { $0 + dx }; talkTo = talkTo.map { $0 + dx }
        func shift(_ c: inout Chain) { for i in c.p.indices { c.p[i] = c.p[i] + Vec(x: dx * 0.8, y: -dy * 0.2) } }
        shift(&hat); shift(&scarfTail); shift(&tails[0]); shift(&tails[1])
        lag = lag - Vec(x: max(-3, min(3, dx * 0.12)), y: max(-3, min(3, dy * 0.12)))
    }

    /// Nothing underfoot any more: tumble for a moment, then hang on a parachute
    func fall(from h: Double) {
        perform(.fall)
        height = max(h, 0.1); airborne = true; vy = 20; opensAt = h < 190 ? 0.12 : 0.42
    }
    /// Position while hanging on balloons
    func carried(to x: Double, height h: Double) { self.x = x; height = h; vx = 0 }
    func touchDown() {
        height = 0; landed = 0.15; squashV = -2; drift = 0
        onStep?(x - 4); onStep?(x + 4); onLand?()
        perform(.idle)
    }

    /// The parachute is out
    var isGliding: Bool { action == .fall && airborne && actionTime > opensAt }

    /// Speed under the parachute: brisk high up, gentle near the ground
    private var sinking: Double { 85 + min(130, height * 0.22) }

    func headKick() { lagV = lagV + Vec(x: dir * 60, y: -45) }

    /// Ready for a break
    func longForRest() { tired = max(tired, limit + 12) }

    func perform(_ a: Action) {
        action = a
        actionTime = 0
        holding = false
        upAt = nil; helpComing = false
        if ![.walk, .run, .push].contains(a) { goal = nil }
        switch a {
        case .idle:
            timer = .random(in: 1.8...4.5)
            stance = dir * [0.05, 0.2, 0.35, 0.5].randomElement()!
            habit = Double.random(in: 0...1) < 0.45 ? .random(in: 1...3) : 0
        case .walk:
            timer = .random(in: 4...9); chooseDirection(); pace = .random(in: 0.78...1.14)
            // People walk to a place, not for a while
            if !controlled { goal = min(max(x + dir * .random(in: 60...290), minX + 34), maxX - 34) }
        case .run: timer = .random(in: 2.5...5); chooseDirection()
        case .jump: timer = 1.6; jumpDelay = 0.22; runningJump = abs(vx) > 20
        case .sit: timer = .random(in: 6...12); habit = .random(in: 0...3); habitIn = .random(in: 7...16)
        case .wave: timer = 2.6
        case .reach: timer = 4
        case .nap: timer = .random(in: 9...15)
        case .dance: timer = .random(in: 4...6)
        case .cheer: timer = 2.4
        case .slide: timer = .random(in: 2.2...3.6); chooseDirection()
        case .scoop: timer = 0.9
        case .throwBall: timer = 1.15
        case .hit: timer = 0.95
        case .duck: timer = 0.8
        case .push: timer = 60
        case .shake: timer = 2.1
        case .highFive: timer = 1.3
        case .hug: timer = 2.2
        case .bow: timer = 1.5
        case .petting: timer = 2.6
        case .sulk: timer = 30
        case .pat: timer = 2.4
        case .stretch: timer = 2.3
        case .peek: timer = .random(in: 2.2...3.4)
        case .fall, .slip, .trip: timer = 60
        case .wobble, .scratch: timer = 2
        case .dust: timer = 2.5
        case .pant: timer = 2.9
        case .yawn: timer = 2.2
        case .think: timer = .random(in: 2.4...4)
        case .shiver: timer = 3
        case .sneeze: timer = 2.5
        case .wipe: timer = 2
        case .fan: timer = .random(in: 2.2...3.4)
        case .brace: timer = .random(in: 3...5)
        case .stomp: timer = 1.9
        case .point: timer = 3
        case .lend: timer = 1.9
        case .water: timer = 4
        case .sniff: timer = 3
        case .blow: timer = 3.2
        case .hold, .float: timer = 60
        }
    }

    private func chooseDirection() {
        if Double.random(in: 0...1) < 0.35 { dir = -dir }
        if x > maxX - 90 { dir = -1 }
        if x < minX + 90 { dir = 1 }
    }

    private func next() {
        if action == .nap { return perform(Bool.random() ? .stretch : .yawn) } // nobody jumps straight up from a nap
        if isDown { return perform(.dust) }
        if effort > 0.55, height == 0, action != .pant { effort *= 0.5; return perform(.pant) }
        if !isResting, tired > limit {
            if let s = findSeat?(), abs(s - x) > 5 { // stroll over to a free spot first
                perform(.walk)
                goal = s
                return
            }
            let sleepy = [.bear, .pig].contains(species) || weather == .starry ? 0.5 : 0.2
            let extra = Double.random(in: 2...8)
            perform(!weather.isWet && Double.random(in: 0...1) < sleepy ? .nap : .sit)
            timer = min(80, (tired + extra) / (1 - Self.restShare))
            limit = .random(in: 3...11)
            return
        }
        var options: [(Action, Double)] = [(.walk, 38), (.run, 17), (.idle, 13), (.wave, 7), (.jump, 9), (.dance, 6), (.stretch, 5), (.peek, 6), (.scratch, 5), (.think, 6), (.yawn, 4)]
        options += Self.moves(for: weather)
        if weather.isWet || weather == .wind || weather == .fog { options.removeAll { $0.0 == .dance || $0.0 == .stretch } }
        switch species { // everyone has a favourite
        case .penguin: if weather == .snow { options.append((.slide, 22)) }
        case .bunny: options.append((.jump, 34))
        case .deer: options += [(.run, 24), (.jump, 8)]
        case .mushroom: options.append((.dance, 22))
        case .dragon: options.append((.jump, 26))
        case .horse, .tiger: options.append((.run, 22))
        case .monkey: options += [(.jump, 18), (.scratch, 12)]
        case .goat: options.append((.jump, 14))
        case .rooster: options.append((.stretch, 10))
        case .dog: options += [(.run, 12), (.wave, 10)]
        case .rat: options.append((.peek, 14))
        case .elf, .frost, .fox, .bear, .worker, .ox, .snake, .pig: break // the bear and the pig nap more, see above
        }
        if weather.hasCatch { options.append((.reach, 12)) }
        if [.blossom, .sunny, .spring].contains(weather) { options += [(.dance, 8), (.jump, 6)] }
        if action == .run { options.append((.jump, 25)) }
        options.removeAll { $0.0 == action && action != .walk }
        var r = Double.random(in: 0..<options.reduce(0) { $0 + $1.1 })
        for (a, w) in options { r -= w; if r < 0 { return perform(a) } }
    }

    func update(dt: Double) {
        time += dt
        timer -= dt
        tired = min(90, max(-20, tired + (isResting ? Self.restShare - 1 : Self.restShare) * dt))
        actionTime += dt
        snowed = max(0, snowed - dt * 0.3)
        if timer <= 0 && !airborne && goal == nil { if controlled { perform(.idle) } else { faceTo = nil; next() } }
        if let g = goal, [.walk, .run, .push].contains(action) {
            dir = g >= x ? 1 : -1
            if abs(g - x) < 2.5 { goal = nil; perform(.idle) } else if !controlled, actionTime > 30 { goal = nil; timer = 0 } // the window got smaller
        }
        // Brake so as to come to rest right at the goal
        func toward(_ v: Double) -> Double { let top = v * tempo * (controlled ? 1 : pace * (weather == .fog ? 0.82 : 1) * (1 + 0.28 * breeze * dir)); return dir * (goal.map { min(top, (2 * 75 * abs($0 - x)).squareRoot() * 0.9 + 3) } ?? top) }

        // -- Target pose
        var t = Pose()
        var targetV = 0.0
        gripTo = [nil, nil]
        t.umbrella = weather.isWet || sharesUmbrella ? 1 : 0
        t.lamp = outfit.lantern && ![.shake, .highFive, .hug, .petting, .pat, .nap, .dance, .cheer, .fall, .hold, .float].contains(action) ? 1 : 0
        t.shade = [.wave, .shake, .highFive, .hug, .bow, .yawn, .wipe, .nap, .sneeze].contains(action) || talking ? 0 : 1
        t.scarf = weather == .snow || weather == .wind || weather == .fog ? 1 : 0
        breeze = mix(breeze, gust, 1 - exp(-3 * dt))
        t.headTilt = sin(time * 0.9) * 0.03
        glanceIn -= dt
        if glanceIn < 0 { 
            // The eyes jump to something new and rest there; big shifts come with a blink
            let old = glance
            glance = [-0.6, -0.25, 0, 0, 0.25, 0.6].randomElement()!; glanceIn = Double.random(in: 0...1) < 0.25 ? .random(in: 0.5...0.9) : .random(in: 1.4...4)
            if abs(glance - old) > 0.5, Double.random(in: 0...1) < 0.6 { blink = 0.12 }
        }

        switch action {
        case .idle:
            t.yaw = stance + glance * 0.12; t.gaze = glance * 0.9; t.lookX = glance * 1.1; t.gait = abs(vx) > 6 ? 0.6 : 0
        case .walk:
            targetV = toward(31); t.yaw = 0.8 * dir; t.gait = min(1, 0.3 + abs(vx) / 22); t.lean = 0.03 * dir; t.lookX = glance
            t.gaze = actionTime < 0.35 ? 0.15 * dir : glance * dir < -0.2 ? glance * 0.9 : glance * 0.3 // looks around on the way
        case .run:
            targetV = toward(92); t.yaw = 0.95 * dir; t.gait = min(1, 0.3 + abs(vx) / 30); t.run = min(1, abs(vx) / 60); t.lean = 0.13 * dir; t.mouth = 0.5
        case .jump:
            t.yaw = 0.6 * dir; t.mouth = 0.8
            if runningJump { targetV = 88 * dir }
            if jumpDelay > 0 {
                jumpDelay -= dt
                t.crouch = 1
                if jumpDelay <= 0 { vy = 172; airborne = true; squashV = 3.4 }
            } else if airborne { t.air = 1; t.happy = 1 } else { t.happy = 1; targetV *= 0.3; timer = min(timer, 0.35) }
        case .sit:
            habitIn -= dt
            if habitIn < 0 { habit = .random(in: 0...3); habitIn = .random(in: 7...16) }
            t.sit = 1; t.yaw = glance * 0.2; t.gaze = glance * 0.7; t.lookX = glance; t.headTilt += sin(time * 0.8) * 0.05
            // Now and then smile to themselves or gaze up at the sky
            let mood = sin(time * 0.37)
            if mood > 0.75 { t.happy = 1; t.mouth = 0.3 } else if mood < (weather == .starry ? 0.4 : -0.6) { t.pitch = 0.8; t.yaw = 0.3 }
        case .nap:
            // Nod off: the head sinks slowly, then jerks up a little
            let nod = (time * 0.13).truncatingRemainder(dividingBy: 1)
            t.sit = 1; t.yaw = 0.25; t.eyeOpen = actionTime < 1.4 ? 0.45 : 0; t.pitch = -0.35 - 0.5 * min(1, nod * 1.15) + sin(time * 1.4) * 0.1; t.headTilt = 0.1 + 0.14 * nod
        case .wave:
            t.wave = 1; t.yaw = 0.12; t.headTilt = 0.1 + sin(time * 6) * 0.03; t.happy = 1; t.mouth = 0.7
        case .reach:
            t.reach = 1; t.yaw = 0.35; t.pitch = 0.9; t.mouth = 0.35
        case .dance:
            let b = sin(time * 7)
            t.yaw = b * 0.4; t.headTilt = b * 0.2; t.lean = b * 0.1; t.crouch = 0.35 + 0.35 * cos(time * 14)
            t.cheer = 0.55 + 0.45 * b; t.happy = 1; t.mouth = 0.6
        case .cheer:
            t.cheer = 1; t.happy = 1; t.mouth = 0.9; t.headTilt = sin(time * 9) * 0.08; t.crouch = max(0, sin(time * 12)) * 0.6
        case .slide:
            t.slide = 1; t.yaw = 0.95 * dir; t.headTilt = -0.75 * dir; t.happy = 1; t.mouth = 0.5
            targetV = 120 * dir * min(1, timer / 0.9)
        case .scoop:
            t.scoop = 1; t.crouch = 1; t.yaw = 0.6 * dir; t.lean = 0.3 * dir; t.pitch = -0.5
        case .throwBall:
            t.yaw = 0.7 * dir
            if actionTime < 0.42 { t.scoop = 1; t.crouch = 1; t.lean = 0.3 * dir }
            else if actionTime < 0.72 { t.throwing = 1; t.swing = -1; t.lean = -0.2 * dir; holding = true; t.mouth = 0.3 }
            else {
                if holding { holding = false; onThrow?() }
                t.throwing = 1; t.swing = 1; t.lean = 0.24 * dir; t.mouth = 0.8
            }
        case .hit:
            t.flinch = 1; t.lean = -0.32 * dir; t.happy = 0; t.eyeOpen = actionTime < 0.6 ? 0 : 1; t.mouth = 0.6; t.yaw = 0.35 * dir
            if actionTime < 0.18 { targetV = -70 * dir }
        case .duck:
            t.crouch = 1.5; t.scoop = 0.3; t.yaw = 0.5 * dir; t.eyeOpen = 0; t.pitch = -0.7
        case .push:
            targetV = species == .worker ? 42 * dir * min(1, abs((goal ?? 999) - x) / 26 + 0.18) : toward(25); t.yaw = 0.9 * dir; t.gait = 1; t.push = 1; t.lean = 0.3 * dir
        case .shake:
            t.yaw = 0.7 * dir; t.contact = 1; t.happy = actionTime > 0.5 ? 1 : 0; t.mouth = 0.5; t.lean = 0.07 * dir
            t.headTilt = sin(actionTime * 12) * 0.03
        case .highFive:
            t.yaw = 0.7 * dir; t.mouth = 0.9
            if actionTime < 0.9 { t.contact = 1; t.lean = (actionTime < 0.36 ? -0.1 : 0.12) * dir }
            if actionTime > 0.36 { t.happy = 1 }
        case .hug:
            t.yaw = 0.75 * dir; t.happy = 1; t.mouth = 0.2; t.lean = 0.1 * dir + sin(actionTime * 4) * 0.04
            t.hug = actionTime < 1.75 ? 1 : 0; t.headTilt = 0.12 * dir
        case .sulk:
            t.sad = 1; t.yaw = 0.3 * dir; t.pitch = -1; t.crouch = 0.35; t.lean = 0.08 * dir; t.eyeOpen = 0.7; t.headTilt = 0.1 * dir
        case .pat:
            t.yaw = 0.7 * dir; t.contact = 1; t.happy = actionTime > 0.8 ? 1 : 0; t.lean = 0.05 * dir
        case .petting:
            t.yaw = 0.7 * dir; t.contact = 1; t.crouch = 0.9; t.lean = 0.2 * dir; t.happy = actionTime > 0.5 ? 1 : 0; t.mouth = 0.4; t.pitch = -0.5
        case .stretch:
            let k = sin(min(1, actionTime / 2) * .pi)
            t.stretch = k; t.eyeOpen = k > 0.35 ? 0 : 1; t.mouth = k > 0.5 ? 0.9 : 0.1; t.pitch = 0.7 * k; t.lean = -0.05 * dir * k; t.headTilt = 0.1 * k; t.yaw = 0.15 * dir
        case .peek:
            t.brow = 1; t.yaw = 0.65 * sin(actionTime * 1.5) * dir; t.lookX = t.yaw; t.pitch = 0.35; t.lean = 0.07 * dir; t.crouch = 0.1
        case .fall:
            targetV = 0
            t.umbrella = 0 // both hands are on the lines
            if isGliding {
                t.cheer = 1; t.air = 0.3; t.happy = actionTime > opensAt + 0.7 && height > 60 ? 1 : 0; t.mouth = 0.4
                t.lean = sin(actionTime * 2.1) * 0.15 + max(-0.1, min(0.1, vx * 0.0012)); t.yaw = sin(time * 0.95) * 0.4; t.pitch = -0.3
            } else { t.air = 1; t.flinch = 1; t.mouth = 0.9; t.yaw = 0.4 * dir; t.lean = sin(time * 9) * 0.14; t.pitch = -0.5 }
        case .slip, .trip, .wobble, .dust, .lend, .pant, .yawn, .scratch, .think, .shiver, .sneeze, .wipe, .fan, .brace, .stomp, .point, .water, .sniff, .blow, .hold, .float: move(&t, &targetV, dt)
        case .bow:
            let down = sin(min(1, actionTime / 1.2) * .pi)
            t.yaw = 0.7 * dir; t.lean = 0.5 * down * dir; t.pitch = -0.6 * down; t.headTilt = 0.25 * down * dir; t.happy = down > 0.4 ? 1 : 0
        }
        if let f = faceTo, vx.magnitude < 12, ![.walk, .run, .push, .hit].contains(action) {
            dir = f >= x ? 1 : -1
            if [.idle, .wave, .cheer].contains(action) { t.yaw = 0.6 * dir; t.gaze = 0; t.lookX = 0.5 * dir }
        }
        relaxArms(&t)
        lookOver(&t)

        // Chatting with the neighbour: the one talking nods along, the other listens
        if let n = talkTo, [.idle, .sit].contains(action) {
            let d = n > x ? 1.0 : -1.0
            t.yaw = 0.4 * d; t.gaze = 0.3 * d; t.lookX = 0.7 * d; t.pitch = 0
            if talking, sin(time * 0.9) > -0.3 { hold(spare, torso(Vec(x: side(spare) * (11 + sin(time * 3.7) * 2), y: 11 + sin(time * 5.1) * 3.5))) } // talks with the hands
            if talking { t.mouth = 0.15 + 0.5 * abs(sin(time * 8.3) * sin(time * 3.1)); t.headTilt += sin(time * 4.1) * 0.05; t.pitch = sin(time * 3.3) * 0.15 }
            else { t.mouth = 0; t.happy = sin(time * 0.9) > 0.3 ? 1 : 0; t.pitch = -0.25 * max(0, sin(time * 2.7)) * max(0, sin(time * 0.7)) }
        }

        // On a window that is being moved: hold on and enjoy the ride
        shock = mix(shock, min(1, ride.length / 520), 1 - exp(-(ride.length > 60 ? 12 : 3) * dt))
        if shock > 0.05, action != .fall, action != .float {
            targetV *= 1 - shock
            t.lean -= max(-0.28, min(0.28, ride.x / 2200)); t.mouth = max(t.mouth, shock * 0.8); t.cheer = max(t.cheer, shock * 0.9); t.eyeOpen = 1
            if action == .nap, shock > 0.4 { perform(.sit) }
            if t.sit == 0 { t.crouch = max(t.crouch, shock * 0.7) }
        }

        if let c = cursor, c.length < 190, [.idle, .sit].contains(action) {
            let to = max(-1, min(1, c.x / 80))
            t.yaw = to * 0.35; t.gaze = to * 0.55; t.lookX = max(-1, min(1, c.x / 70)); t.pitch = max(-0.5, min(0.9, c.y / 110))
        }

        // -- In a handshake or high five, both hands reach for the same point midway
        if let f = faceTo, [.shake, .highFive, .petting, .pat].contains(action) {
            let half = (f - x) / 2
            let aim = action == .pat ? Vec(x: half * 2 - dir * 9, y: 33 + abs(sin(actionTime * 7)) * 3.5)
                : action == .petting ? Vec(x: half * 2 - dir * 5 + sin(actionTime * 8) * 3, y: 35)
                : action == .shake ? Vec(x: half, y: 30 + (actionTime > 0.35 ? sin(actionTime * 13) * 2.6 : 0))
                : actionTime < 0.36 ? Vec(x: half - dir * 10, y: 45) : Vec(x: half, y: 52)
            contactPoint = mix(contactPoint, aim, 1 - exp(-20 * dt))
        }

        // -- Wind pushes everybody over a little
        t.lean -= 0.1 * breeze * (action == .brace || pose.sit > 0.5 ? 0 : 1)

        // -- Hands on their way somewhere
        for i in 0...1 {
            guard let to = gripTo[i] else { continue }
            let w = i == 0 ? pose.gripL : pose.gripR
            grip[i] = w < 0.06 ? to : mix(grip[i], to, 1 - exp(-26 * dt))
            if i == 0 { t.gripL = 1 } else { t.gripR = 1 }
        }

        // -- Blinking
        blinkIn -= dt
        if blinkIn < 0 { blink = 0.13; blinkIn = Double.random(in: 0...1) < 0.2 ? 0.3 : .random(in: 2...5) }
        if blink > 0 { blink -= dt; t.eyeOpen = 0 }

        // -- Horizontal motion, turning around at the edges
        if action != .fall, action != .float {
            if x > maxX - 24 { dir = -1; targetV = min(targetV, 0) }
            if x < minX + 24 { dir = 1; targetV = max(targetV, 0) }
        }
        if pose.sit > 0.25 { targetV = 0 }
        if [.walk, .run, .push].contains(action) { // slow down, turn around, then set off the other way
            if vx * dir < -14 { t.yaw = 0.8 * -dir; targetV = 0 } else if pose.yaw * dir < 0.15 { targetV = 0 }
        }
        if airborne {
            if action == .fall { // drift back over the Dock
                let to = aim - x, left = max(0.4, height / sinking)
                vx = mix(vx, to / left * 1.5 + (isGliding && height > 60 ? cos(actionTime * 2.1) * 24 : 0), 1 - exp(-4 * dt))
            } else { vx = mix(vx, targetV, 1 - exp(-1.5 * dt)) }
            ax = 0
        } else {
            let most = pose.run > 0.4 || action == .hit || action == .slide ? 420.0 : 190
            ax = mix(ax, max(-most, min(most, (targetV - vx) * 7)), 1 - exp(-20 * dt))
            vx += ax * dt
        }
        x = action == .fall ? x + vx * dt : action == .float ? x : min(max(x + vx * dt, minX + 8), maxX - 8)
        // Lean into acceleration, lean back when braking
        t.lean += max(-0.16, min(0.16, ax * 0.0007))
        if landed > 0 { landed -= dt; t.crouch = max(t.crouch, 0.9) }

        // -- Standing around, the weight moves from one leg to the other
        footingIn -= dt
        if footingIn < 0 { footingIn = .random(in: 2.5...6.5); footingTo = [-1, 1, 1, -1, 0].randomElement()! }
        footingV += ((footingTo - footing) * 16 - footingV * 6.5) * dt; footing += footingV * dt
        let still = max(0, 1 - pose.gait - pose.sit - pose.air)
        t.lean -= footing * 0.035 * still; t.headTilt += footing * 0.04 * still
        pose.spring(to: t, velocity: &poseV, dt)

        // -- Getting out of breath, and catching it again
        effort = max(0, min(1, effort + (action == .run && abs(vx) > 40 ? 0.17 : action == .dance ? 0.06 : -0.09) * dt))
        breath += (2.1 + effort * 5.5) * dt
        riskFalling(dt)
        dress(dt)

        // -- Gait phase follows from the distance covered, so planted feet don't slip even when setting off
        let (stride, duty) = stridePattern
        phase += abs(vx) * duty / (stride * max(0.3, min(1, pose.gait))) * dt
        phase -= floor(phase)

        // -- Jumping and landing rebound
        if airborne {
            vy -= (species == .dragon && vy < 20 ? 150 : 520) * dt // the dragon glides down
            if action == .fall {
                if isGliding { vy = mix(vy, -sinking - 8 * sin(actionTime * 4.2), 1 - exp(-7 * dt)) }
            }
            height += vy * dt
            if height <= 0 {
                height = 0; airborne = false; landed = 0.15; squashV = -3.2
                onStep?(x - 4); onStep?(x + 4)
                if action == .stomp { onEvent?(.splash) }
                if action == .fall { onLand?(); vx = 0; perform(.cheer); timer = 1.1 }
            }
        }
        squashV += (-squash * 260 - squashV * 15) * dt
        squash += squashV * dt

        // -- Head and arms are attached loosely: they trail behind sudden moves and swing out afterwards
        let level = hip.y + height, speedY = started ? max(-400, min(400, (level - bodyY) / dt)) : 0
        let push = Vec(x: max(-900, min(900, (vx - lastVX) / dt)), y: airborne ? 0 : max(-900, min(900, (speedY - bodyVY) / dt)))
        bodyY = level; bodyVY = speedY; lastVX = vx
        lagV = (lagV - lag * (210 * dt) - push * (0.8 * dt)) * exp(-11 * dt)
        lag = lag + lagV * dt
        if lag.length > 4 { lag = lag * (4 / lag.length) }

        // -- The moment a foot lands
        if !airborne && pose.gait > 0.5 {
            for i in 0...1 {
                let planted = footCycle(i).planted
                if planted && !lastPlant[i] { onStep?(x + foot(i).x) }
                lastPlant[i] = planted
            }
        }

        // -- Inertia of the hat tip and scarf
        if abs(pose.yaw) > 0.15 { back = mix(back, pose.yaw > 0 ? 1 : -1, 1 - exp(-6 * dt)) }
        let sway = sin(time * 1.7) * 0.06
        let hatCalm = [Vec(x: -0.3 * back + sway, y: 0.95), Vec(x: -0.75 * back + sway, y: 0.62), Vec(x: -0.97 * back, y: -0.15)]
        let flutter = sin(time * 9) * 0.12 * (0.3 + abs(vx) / 60)
        let blow = min(1, abs(vx) / 80)
        let tail = Vec(x: -back * mix(0.35, 0.95, blow), y: mix(-0.93, -0.25, blow) + flutter)
        let w = Vec(x: x, y: height)
        let hatRoot = head(Vec(x: 0, y: 15)) + w, scarfRoot = self.scarfRoot + w
        // Everything loose streams along with the wind
        let ripple = sin(time * 11) * 0.22 * breeze
        func blown(_ v: Vec, _ k: Double) -> Vec { mix(v, Vec(x: 0.98, y: 0.05 + ripple), min(0.92, breeze * k)) }
        let rests = [tail, tail, Vec(x: tail.x, y: tail.y - flutter * 2)].map { blown($0, 0.85) }
        let hatRest = [hatCalm[0], blown(hatCalm[1], 0.45), blown(hatCalm[2], 0.75)]
        if !started {
            started = true; dressNow()
            for i in 0...1 { let (r, d) = tailRest(i, blow: blow); tails[i].reset(root: r + w, rest: d) }
            hat.reset(root: hatRoot, rest: hatRest); scarfTail.reset(root: scarfRoot, rest: rests)
        }
        hat.step(root: hatRoot, rest: hatRest, stiffness: 190, damping: 8, dt: dt)
        if species.hasTails {
            for i in 0...1 { let (r, d) = tailRest(i, blow: blow); tails[i].step(root: r + w, rest: d.enumerated().map { blown($1, 0.2 * Double($0)) }, stiffness: 110, damping: 6, dt: dt) }
        }
        scarfTail.step(root: scarfRoot, rest: rests, stiffness: 120, damping: 7, dt: dt)
    }

    /// Rest directions of the fox tail and the frost elf's twin tails
    private func tailRest(_ i: Int, blow: Double) -> (Vec, [Vec]) {
        if species == .fox {
            let s = sin(time * 2.3) * 0.18
            return (hip + Vec(x: -back * 7, y: 2), [Vec(x: -back * 0.95, y: 0.2 + s * 0.5), Vec(x: -back * mix(0.65, 0.95, blow), y: mix(0.75, 0.25, blow) + s), Vec(x: -back * mix(-0.1, 0.8, blow), y: mix(1, 0.5, blow))])
        }
        if species == .dragon {
            let s = sin(time * 1.9) * 0.2
            return (hip + Vec(x: -back * 7, y: 0), [Vec(x: -back * 0.97, y: -0.15), Vec(x: -back * 0.9, y: 0.25 + s), Vec(x: -back * mix(0.45, 0.85, blow), y: mix(0.85, 0.4, blow) + s)])
        }
        func tail(_ a: (Double, Double), _ b: (Double, Double), _ c: (Double, Double), y: Double = 1) -> (Vec, [Vec]) {
            (hip + Vec(x: -back * 7, y: y), [a, b, c].map { Vec(x: -back * $0.0, y: $0.1) })
        }
        let w = sin(time * 2) * 0.16
        switch species {
        case .rat: return tail((0.97, -0.25), (0.95, 0.15 + w), (mix(0.45, 0.85, blow), 0.85 + w))
        case .ox: return tail((0.95, 0.2), (mix(0.55, 0.9, blow), mix(-0.75, -0.2, blow) + w), (mix(0.2, 0.85, blow) + w, mix(-0.95, -0.3, blow)))
        case .horse: return tail((0.9, 0.5), (mix(0.7, 0.95, blow), mix(-0.5, 0.05, blow) + w * 0.5), (mix(0.25, 0.95, blow) + w, mix(-0.95, -0.2, blow)), y: 3)
        case .tiger: return tail((0.97, -0.1), (0.85, 0.45 + w), (mix(0.1, 0.7, blow) + w, 0.95))
        case .monkey: return tail((0.97, 0.05), (0.7, 0.7 + w), (0.1 + w, 1))
        case .dog: let q = sin(time * (action == .wave || pose.happy > 0.5 ? 17 : 6)) * 0.35; return tail((0.75, 0.65), (0.25 + q, 0.95), (-0.5 + q, 0.7), y: 3)
        case .snake: return (Vec(x: hip.x - back * 7, y: 3.2), [Vec(x: -back, y: -0.05), Vec(x: -back, y: -0.05 + w * 0.4), Vec(x: -back * 0.8, y: 0.45 + w * 1.5)])
        default: break
        }
        let s = side(i), b = -back * blow
        if species == .bunny { // long ears; one tip flops over
            let droop = pose.sad * 0.9
            return (head(Vec(x: s * 8.5 * cos(faceTheta) - face * 2, y: 14)),
                    [Vec(x: s * (0.22 + droop) + b * 0.45, y: 1 - droop * 0.6), Vec(x: s * (i == 1 ? 0.45 : 0.2) + b * 0.8, y: mix(i == 1 ? 0.85 : 1, 0.55, blow) - droop * 1.6), i == 1 ? Vec(x: 0.8 + b, y: 0.25 - droop) : Vec(x: b * 0.9, y: mix(1, 0.3, blow) - droop * 1.8)])
        }
        return (head(Vec(x: s * 18.5 - face * 4, y: 4)), [Vec(x: s * 0.6 + b * 0.5, y: -0.75), Vec(x: s * 0.2 + b, y: mix(-1, -0.45, blow)), Vec(x: -s * 0.15 + b, y: mix(-1, -0.3, blow))])
    }

    /// Everything the eye can see, in pixels. If it barely differs from the last drawing, skip the redraw.
    func visible(_ px: Double) -> [Double] {
        let w = Vec(x: x, y: height), p = pose
        var pts = [hand(0), hand(1), foot(0), foot(1), head(Vec(x: 0, y: 15)), head(Vec(x: 20, y: 0)), hip]
        if species.hasHat { pts += hat.p.map { $0 - w } }
        if p.scarf > 0.02 { pts += scarfTail.p.map { $0 - w } }
        if species.hasTails { pts += tails[0].p.map { $0 - w }; pts += tails[1].p.map { $0 - w } }
        var out: [Double] = []
        out.reserveCapacity(pts.count * 2 + 16)
        for q in pts { out.append(q.x * px); out.append(q.y * px) }
        let twitch = max(0, sin(time * 0.8) - 0.95) + max(0, sin(time * 0.8 + 1) - 0.95) + max(0, sin(time * 0.9 + 1.7) - 0.95)
        out += [p.yaw * 26, face * 26, dressed * 24, p.shade * 12, p.lamp * 20, p.down * 20, p.eyeOpen * 9, p.happy * 9, p.mouth * 8, p.lookX * 2.5, p.pitch * 4, p.sad * 6, p.sit * 6, p.slide * 40,
                footAngle(0) * 8, footAngle(1) * 8, snowed * 5, holding ? 9 : 0, action == .water || action == .blow ? actionTime * 40 : 0, species == .dragon ? wingBeat * 14 : 0, twitch * sin(time * 32) * 40]
        if p.umbrella > 0.02 { let c = canopy; out += [c.x * px, c.y * px, p.umbrella * 30, sin(time * 1.3) * 1.6] } else { out += [0, 0, 0, 0] }
        return out
    }

    /// Dragon wings: slow breathing at rest, quick beats in the air or when excited
    var wingBeat: Double { airborne || action == .float ? sin(time * 24) : action == .cheer || action == .dance ? sin(time * 14) * 0.7 : -0.25 + sin(time * 2) * 0.15 + pose.run * sin(time * 12) * 0.4 }

    // MARK: Skeleton

    private var stridePattern: (Double, Double) { (mix(15, 21, pose.run), mix(0.6, 0.38, pose.run)) }

    private func footCycle(_ i: Int) -> (planted: Bool, k: Double) {
        let p = (phase + (i == 0 ? 0 : 0.5)).truncatingRemainder(dividingBy: 1)
        let duty = stridePattern.1
        return p < duty ? (true, p / duty) : (false, (p - duty) / (1 - duty))
    }

    var theta: Double { pose.yaw * 0.95 }
    func side(_ i: Int) -> Double { i == 0 ? -1 : 1 }
    /// Where the head points: it turns further than the shoulders
    var face: Double { max(-1, min(1, pose.yaw + pose.gaze)) }
    var faceTheta: Double { face * 0.95 }

    /// Centre of the pelvis
    var hip: Vec {
        let bob = pose.gait * (mix(0.9, 2.4, pose.run) * cos(phase * 4 * .pi + mix(.pi, 0.6, pose.run)))
        let breathe = sin(breath) * (0.25 + effort * 0.55)
        let y = 15.5 + bob - pose.crouch * 5.5 + breathe
        // The pelvis moves over the supporting leg, both when walking towards us and when standing around
        let over = pose.gait * sin(phase * 2 * .pi) * -1.1 * cos(theta) + footing * 1.5 * max(0, 1 - pose.gait - pose.sit - pose.air)
        return Vec(x: over, y: mix(mix(y, 3.5 + breathe, pose.sit), 4.6 + breathe, pose.down))
    }

    /// Side-to-side roll of the torso with each step; the penguin waddles
    private var roll: Double { pose.gait * sin(phase * 2 * .pi) * (species == .penguin ? 0.15 : species == .bear ? 0.07 : 0.03) }

    /// Torso space → character space (leaning around the pelvis)
    func torso(_ p: Vec) -> Vec {
        let a = -pose.lean + roll, c = cos(a), s = sin(a)
        return hip + Vec(x: p.x * c - p.y * s, y: p.x * s + p.y * c)
    }

    /// Head space → character space
    func head(_ p: Vec) -> Vec {
        let a = -pose.headTilt - pose.lean * 0.4, c = cos(a), s = sin(a)
        let q = Vec(x: p.x, y: p.y + 15)
        return torso(Vec(x: face * 1.5, y: 21)) + lag * 0.3 + Vec(x: q.x * c - q.y * s, y: q.x * s + q.y * c)
    }

    var scarfRoot: Vec { torso(Vec(x: -back * 7, y: 20)) }

    func hipJoint(_ i: Int) -> Vec { hip + Vec(x: side(i) * 4.6 * cos(theta), y: 0) }

    func foot(_ i: Int) -> Vec {
        let c = footCycle(i), stride = stridePattern.0
        let f = max(-1, min(1, pose.yaw * 1.25))
        var g = Vec(x: side(i) * 4.4 * cos(theta), y: 0)
        let stand = Vec(x: side(i) * 5 * cos(theta) + side(i) * 1.2, y: 0)
        if c.planted {
            g.x += f * stride * (0.5 - c.k)
        } else {
            let e = c.k * c.k * (3 - 2 * c.k)
            g.x += f * stride * (e - 0.5)
            g.y = sin(c.k * .pi) * mix(4, 9, pose.run)
        }
        var p = mix(stand, g, pose.gait)
        // Tuck the legs in mid-air
        p = mix(p, Vec(x: side(i) * 5 + f * (i == 0 ? -4 : 4), y: i == 0 ? 4 : 6), pose.air)
        // Feet slipping away, then legs stretched out on the ground
        p = p + Vec(x: f * 11, y: i == 0 ? 2.5 : 5) * pose.skid * (1 - pose.down)
        p = mix(p, hip + Vec(x: f * 15 + side(i) * 2.2, y: -3.6 + (i == 0 ? 0 : 0.7)), pose.down)
        // Swing the legs while seated, in bouts rather than like clockwork
        let swing = sin(time * 2.6 + (i == 0 ? 0 : 2.2)) * (action == .nap ? 0.2 : 0.3 + 0.9 * max(0, sin(time * 0.43))) - shock * (i == 0 ? 1.5 : -1)
        return mix(p, Vec(x: side(i) * (species == .penguin ? 7.5 : 6) + swing * 1.6 + pose.yaw * 2, y: -11 + swing * 1.4), pose.sit)
    }

    func footAngle(_ i: Int) -> Double {
        let c = footCycle(i)
        let a = c.planted ? (c.k > 0.75 ? -(c.k - 0.75) * 2.2 : 0) : mix(-0.6, 0.35, c.k) * mix(1, 1.6, pose.run)
        return a * pose.gait * (1 - pose.air) * (1 - pose.sit) * (1 - pose.down) + pose.down * 0.85 + pose.skid * 0.4 * (1 - pose.down)
    }

    var frontArm: Int { pose.yaw >= 0 ? 1 : 0 }
    var throwArm: Int { pose.yaw >= 0 ? 0 : 1 }

    func shoulder(_ i: Int) -> Vec { torso(Vec(x: side(i) * 7 * cos(theta) - pose.yaw * 0.5, y: 17.5)) }

    func hand(_ i: Int) -> Vec {
        let s = side(i)
        let opposite = sin((phase + (i == 0 ? 0.25 : 0.75)) * 2 * .pi) * -1
        let a = opposite * mix(0.55, 1.05, pose.run) * pose.gait * pose.yaw * 1.2
        let reachLen = mix(12.5, 10.5, pose.run * pose.gait)
        let sh = shoulder(i)
        var h = sh + Vec(x: s * 3.6 * cos(theta) + sin(a) * reachLen, y: -cos(a) * reachLen + mix(0, 3.5, pose.run * pose.gait))
        h = mix(h, sh + Vec(x: s * 11, y: 6), pose.air)
        h = h + lag * 0.8 + Vec(x: 0, y: sin(time * 2.1 + 0.6) * 0.35)
        h = mix(h, hip + Vec(x: s * 10, y: 1.5), pose.sit * 0.9)
        let f = pose.yaw >= 0 ? 1.0 : -1.0
        h = mix(h, Vec(x: f * 13 + s * 3, y: 5), pose.scoop)
        h = mix(h, sh + Vec(x: f * 12, y: -1 + s), pose.push)
        h = mix(h, sh + Vec(x: s * 11.5, y: 8 + sin(time * 12 + s) * 1.5), pose.cheer)
        h = mix(h, sh + Vec(x: s * 12, y: 3 + sin(time * 26 + s) * 1.5), pose.flinch)
        h = mix(h, sh + Vec(x: s * 6.5, y: 12), pose.stretch)
        h = mix(h, sh + Vec(x: f * (i == frontArm ? 17 : 13), y: i == frontArm ? -4 : 1), pose.hug)
        h = mix(h, hip + Vec(x: -f * 10 + s * 3, y: -2.5), pose.down)
        if i == frontArm { h = mix(h, contactPoint, pose.contact) }
        if i == throwArm { // throw with the rear hand so the ball doesn't cover the face
            h = mix(h, sh + Vec(x: f * mix(-14, 14, (pose.swing + 1) / 2), y: 8 + 5 * (1 - pose.swing * pose.swing)), pose.throwing)
        }
        if i == 1 {
            h = mix(h, sh + Vec(x: 14 + sin(time * 11) * 2.6, y: 7 - sin(time * 11) * 1.2), pose.wave * (1 - pose.lamp))
            h = mix(h, sh + Vec(x: 13, y: 4 + sin(time * 1.8)), pose.reach)
            h = mix(h, head(Vec(x: 19.5 + face * 3, y: 11)), pose.brow * (1 - pose.lamp))
            h = mix(h, sh + Vec(x: 9.5 + pose.yaw, y: 2), pose.umbrella)
        }
        h = mix(h, grip[i], i == 0 ? pose.gripL : pose.gripR * (1 - max(pose.umbrella, pose.lamp)))
        if i == 1 { h = mix(h, sh + mix(Vec(x: 10.5, y: -5 + sin(time * 1.9) * 0.5), Vec(x: 15, y: 9), pose.brow), pose.lamp * (1 - pose.umbrella)) } // lifts the lantern to see further
        if i == 0 && isCarrying { // wave with the left hand while the right is busy
            h = mix(h, sh + Vec(x: -14 + sin(time * 11) * 2.6, y: 7 + sin(time * 11) * 1.2), pose.wave)
        }
        return h
    }

    /// Centre of the umbrella canopy (character space)
    var canopy: Vec { mix(hand(1) + Vec(x: 2, y: 30), Vec(x: 3 + pose.yaw * (sharesUmbrella ? 40 : 4) + pose.lean * 14, y: hip.y + 72 + species.headroom), pose.umbrella) }
}
