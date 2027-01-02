import CoreGraphics
import Foundation

enum PetKind: String, CaseIterable {
    case dog, cat
    var owner: Species { self == .dog ? .elf : .frost }
    var title: String { self == .dog ? "Puppy (Green-Hat Elf's)" : "Kitten (Frost Elf's)" }
}

struct PetPose {
    var yaw = 0.0, headYaw = 0.0, sit = 0.0, lie = 0.0, bow = 0.0, lick = 0.0, wipe = 0.0, crouch = 0.0
    var tilt = 0.0, pitch = 0.0, eye = 1.0, happy = 0.0, tongue = 0.0, wag = 0.3, wiggle = 0.0, swat = 0.0

    /// One spring per parameter (frequency, damping ratio): they speed up, slow down and overshoot slightly instead of starting at full speed
    private static let springs: [(WritableKeyPath<PetPose, Double>, Double, Double)] = [
        (\.yaw, 11, 0.9), (\.headYaw, 13, 0.8), (\.sit, 8.5, 0.78), (\.lie, 5.5, 0.9), (\.bow, 9, 0.75), (\.lick, 9, 0.9), (\.wipe, 9, 0.9),
        (\.crouch, 20, 0.8), (\.tilt, 9, 0.65), (\.pitch, 9, 0.75), (\.eye, 38, 1), (\.happy, 16, 1), (\.tongue, 11, 0.9), (\.wag, 8, 1), (\.wiggle, 14, 1), (\.swat, 16, 0.9),
    ]
    mutating func spring(to t: PetPose, velocity v: inout PetPose, _ dt: Double) {
        for (key, w, z) in Self.springs {
            v[keyPath: key] += (w * w * (t[keyPath: key] - self[keyPath: key]) - 2 * z * w * v[keyPath: key]) * dt
            self[keyPath: key] += v[keyPath: key] * dt
        }
    }
}

private func smooth(_ a: Double, _ b: Double, _ x: Double) -> Double { let t = min(1, max(0, (x - a) / (b - a))); return t * t * (3 - 2 * t) }

/// A small four-legged pet that follows its owner. Same units as Elf.
final class Pet {
    enum Action { case idle, sit, nap, stretch, spin, lick, hop, happy }
    let kind: PetKind
    private(set) var action = Action.idle
    private(set) var pose = PetPose()
    private(set) var x = 0.0, height = 0.0, time = Double.random(in: 0...10), phase = 0.0, squash = 0.0, vx = 0.0
    private(set) var earLift = 0.0            // ear inertia
    private(set) var tail: Chain
    var minX = 0.0, maxX = 1000.0
    var controlled = false                    // the Director is in charge during interactions
    var goal: Double?
    var faceTo: Double?
    var carrying = false

    /// The kitten's prey: cursor position (world space, height above ground), supplied by the Director
    var prey: Vec?
    var preyMoving = false
    enum Hunt { case none, watch, stalk, wiggle, pounce }
    private(set) var hunt = Hunt.none
    private var huntTime = 0.0, bored = 0.0, still = 0.0, pounces = 0

    private var poseV = PetPose(eye: 0, wag: 0)
    private var vy = 0.0, squashV = 0.0, dir = 1.0, back = 1.0, timer = 1.0, actionTime = 0.0
    private var blinkIn = 2.0, blink = 0.0, earV = 0.0, side = 1.0, following = false, launched = false
    private var gaze = 0.0, gazeTilt = 0.0, gazeIn = 0.0
    private var headY = 0.0, headVY = 0.0, headX = 0.0, headVX = 0.0, started = false

    init(_ k: PetKind) {
        kind = k
        tail = Chain(k == .dog ? [3.6, 3.6, 3.4] : [4.4, 4.4, 4.4, 4.2, 4])
        poseV = PetPose(yaw: 0, headYaw: 0, sit: 0, lie: 0, bow: 0, lick: 0, wipe: 0, crouch: 0, tilt: 0, pitch: 0, eye: 0, happy: 0, tongue: 0, wag: 0, wiggle: 0, swat: 0)
    }
    func place(at x: Double) { self.x = x; started = false }

    /// Carried along by the window it is on
    func carry(_ dx: Double) { x += dx; goal = goal.map { $0 + dx }; for i in tail.p.indices { tail.p[i].x += dx * 0.85 }; earV -= max(-6, min(6, dx * 0.5)) }

    /// The ground is gone. Cats and dogs alike land on their feet.
    func fall(from h: Double) { goal = nil; controlled = false; hunt = .none; perform(.idle); height = max(h, 0.1); vy = -1; falling = true }
    private(set) var falling = false
    /// Carried by a balloon
    private(set) var hanging = false
    func carried(to x: Double, height h: Double) {
        if h == 0, hanging { squashV = -2; perform(.idle) }
        hanging = h > 0; self.x = x; height = h; vx = 0; vy = 0
    }

    func perform(_ a: Action) {
        action = a; actionTime = 0; launched = false
        switch a {
        case .idle: timer = .random(in: 1.2...3)
        case .sit: timer = .random(in: 4...8)
        case .nap: timer = .random(in: 9...16)
        case .stretch: timer = 2.4
        case .spin: timer = 2.6
        case .lick: timer = .random(in: 4...6.5)
        case .hop: timer = 1
        case .happy: timer = 2.6
        }
    }

    private func next() {
        // Actions should follow logically: stretch after waking up, sit before lying down
        switch action {
        case .nap: return perform(.stretch)
        case .sit where Double.random(in: 0...1) < 0.4: return perform(kind == .cat && Bool.random() ? .lick : .nap)
        default: break
        }
        let list: [Action] = kind == .dog ? [.sit, .sit, .sit, .stretch, .spin, .hop, .idle, .idle] : [.sit, .sit, .sit, .lick, .lick, .stretch, .idle]
        perform(list.randomElement()!)
    }

    /// close: stay near the owner in the rain, under the umbrella
    func update(dt: Double, owner: Double, ownerDir: Double, ownerSpeed: Double, close: Bool) {
        time += dt; timer -= dt; actionTime += dt

        // -- Where to go: only get up when far behind, then match the owner's speed instead of stopping and starting
        var want = 0.0
        if let g = goal {
            let d = g - x
            if abs(d) < 2 && abs(vx) < 30 { goal = nil; perform(.idle) } else { want = min(122, (2 * 170 * abs(d)).squareRoot() * 0.8) * (d > 0 ? 1 : -1) }
        } else if !controlled {
            if abs(ownerDir) > 0.4 && abs(ownerSpeed) > 8 { side = ownerDir > 0 ? -1 : 1 }
            let spot = min(max(owner + side * (close ? 20 : 36), minX + 14), maxX - 14), d = spot - x
            if abs(d) > (close ? 18 : 44) { following = true }
            if following {
                if abs(d) < 5 && abs(ownerSpeed) < 8 { following = false; if action != .idle { perform(.idle) } }
                else {
                    let lead = abs(d) < 60 ? ownerSpeed : 0
                    want = max(-122, min(122, lead + max(-90, min(90, d * 1.6))))
                    if abs(d) < 4 && abs(want) < 8 { want = 0 }
                }
            }
        }
        if let w = stepHunt(dt) { want = w; following = false }
        // Has to stand up before it can walk
        let upright = max(pose.sit, pose.lie, pose.bow) < 0.35
        if want != 0 { if action != .idle && height == 0 { perform(.idle) }; if abs(want) > 5 && hunt != .pounce { dir = want > 0 ? 1 : -1 } }
        else if timer <= 0 && height == 0 && hunt == .none { if controlled { perform(.idle) } else { next() } }
        let turning = pose.yaw * dir < 0.2 // turn around before speeding up
        let target = upright && !turning ? want : 0
        let accel = abs(target) > abs(vx) ? 190.0 : 260
        if hunt != .pounce { vx += max(-accel * dt, min(accel * dt, target - vx)) }
        let old = x
        // A falling pet drifts back over the Dock instead of jumping there
        x = falling ? x + (min(max(x, minX + 20), maxX - 20) - x) * (1 - exp(-3 * dt)) : min(max(x + vx * dt, minX + 6), maxX - 6)
        let speed = abs(vx)

        // -- Target pose
        var t = PetPose()
        t.wag = kind == .dog ? 0.35 : 0.3
        gazeIn -= dt
        if gazeIn < 0 { // the gaze picks a spot, rests there, then moves on, rather than sweeping back and forth
            gazeIn = .random(in: 0.9...3.2)
            let toOwner = owner > x ? 0.75 : -0.75
            gaze = [toOwner, toOwner, 0, 0.6 * dir, -0.3 * dir].randomElement()!
            gazeTilt = Double.random(in: 0...1) < 0.3 ? .random(in: -0.24...0.24) : 0
        }
        if let f = faceTo { dir = f > x ? 1 : -1; gaze = 0.8 * dir }
        if want != 0 || speed > 6 {
            let fast = smooth(60, 100, speed)
            t.yaw = 0.96 * dir; t.headYaw = 0.92 * dir; t.wag = kind == .dog ? 0.6 : 0.15
            t.pitch = 0.15 - 0.3 * fast
            if kind == .dog { t.tongue = fast }
        } else {
            t.headYaw = gaze; t.tilt = gazeTilt
            switch action {
            case .idle: t.yaw = 0.62 * dir
            case .sit: t.sit = 1; t.yaw = 0.45 * dir
            case .nap:
                t.lie = 1; t.yaw = 0.72 * dir; t.headYaw = 0.6 * dir; t.tilt = 0.06 * dir; t.wag = 0.03
                t.eye = actionTime < 1.6 ? 0.6 : 0; t.pitch = actionTime < 1.6 ? 0 : -0.7
                if actionTime < 0.45 { t.lie = 0; t.sit = 1 }
            case .stretch:
                let hold = smooth(0, 0.7, actionTime) * (1 - smooth(1.7, 2.3, actionTime))
                t.bow = hold; t.yaw = 0.92 * dir; t.headYaw = 0.75 * dir; t.wag = 0.8; t.pitch = 0.7 * hold
                if kind == .cat { t.eye = hold > 0.3 ? 0 : 1 } else { t.happy = hold > 0.4 ? 1 : 0; t.tongue = hold }
            case .spin: // the head turns first and the body follows
                let a = 5.6 * actionTime, fade = 1 - smooth(2.1, 2.6, actionTime)
                t.yaw = mix(dir, cos(a) * dir, fade) * 0.95; t.headYaw = mix(dir, cos(a + 0.75) * dir, fade) * 0.95; t.tilt = 0.14 * fade; t.wag = 0.8; t.tongue = fade; t.crouch = 0.2
            case .lick:
                t.sit = 1; t.yaw = 0.42 * dir; t.eye = 0
                let cycle = actionTime.truncatingRemainder(dividingBy: 2.4)
                t.lick = timer > 0.5 ? 1 : 0; t.wipe = cycle > 1.4 && cycle < 2.2 ? 1 : 0 // a few licks, then a wipe across the face
                t.headYaw = 0.35 * dir; t.tilt = t.wipe * 0.22; t.pitch = -0.35 + (t.wipe > 0 ? -0.2 : 0.35 * sin(time * 8.5))
            case .hop:
                t.yaw = 0.75 * dir; t.headYaw = 0.7 * dir; t.happy = 1; t.tongue = 1; t.wag = 0.9
                if !launched { t.crouch = 1; if actionTime > 0.2 { launched = true; vy = 118; squashV = 2.2 } }
            case .happy:
                t.sit = 1; t.yaw = 0.55 * dir; t.happy = 1; t.wag = 0.9; t.pitch = 0.6; t.tongue = kind == .dog ? 0.9 : 0; t.tilt = sin(actionTime * 3.2) * 0.13
            }
        }
        if hunt != .none, let q = prey { // eyes locked on the cursor
            let dx = q.x - x
            t.headYaw = max(-0.95, min(0.95, dx / 45)); t.pitch = max(-0.8, min(1.6, (q.y - 22) / 28)); t.tilt = 0; t.happy = 0
            if abs(dx) > 14 { t.yaw = 0.9 * (dx > 0 ? 1 : -1) }
            switch hunt {
            case .stalk: t.crouch = 0.8; t.wag = 0.1
            case .wiggle: t.crouch = 1.15; t.wiggle = 1; t.wag = 0.9
            case .watch: if abs(dx) < 26 && q.y < 58 { t.swat = 1 }
            case .pounce, .none: break
            }
        }
        blinkIn -= dt
        if hunt != .none { blinkIn = max(blinkIn, 0.4) }
        if blinkIn < 0 { blink = 0.12; blinkIn = .random(in: 2...5.5) }
        if blink > 0 { blink -= dt; t.eye = 0 }
        pose.spring(to: t, velocity: &poseV, dt)
        if abs(pose.yaw) > 0.12 { back = mix(back, pose.yaw > 0 ? 1 : -1, 1 - exp(-9 * dt)) }

        // -- Gait: phase comes straight from the distance covered, so planted feet stay put
        phase += abs(x - old) / stride
        if action == .spin && speed < 6 { phase += dt * 1.9 }
        phase -= floor(phase)

        // -- Jumping
        if vy != 0 || height > 0 {
            vy -= 520 * dt; if falling { if height > 4 { vy = mix(vy, -85 - min(130, height * 0.22), 1 - exp(-7 * dt)) } }
            height += vy * dt
            if height <= 0 { height = 0; vy = 0; squashV = falling ? -3.6 : -2; falling = false }
        }
        squashV += (-squash * 240 - squashV * 17) * dt; squash += squashV * dt

        // -- Head, ears and tail have inertia and lag slightly behind the body
        let anchor = headAnchor
        if !started { headY = anchor.y; headX = anchor.x }
        headVY += ((anchor.y - headY) * 330 - headVY * 24) * dt; headY += headVY * dt
        headVX += ((anchor.x - headX) * 420 - headVX * 32) * dt; headX += headVX * dt
        let lift = speed / 210 - vy / 240 - headVY / 90
        earV += ((lift - earLift) * 130 - earV * 11) * dt; earLift += earV * dt
        stepTail(dt)
        started = true
    }

    /// Teasing the kitten: watch → stalk → wiggle → pounce. Returns the desired speed, or nil when not hunting
    private func stepHunt(_ dt: Double) -> Double? {
        guard kind == .cat else { return nil }
        bored = max(0, bored - dt)
        guard !controlled, let q = prey, abs(q.x - x) < 300, q.y > -20, q.y < 170 else {
            if hunt != .pounce || height == 0 { if hunt != .none { hunt = .none; perform(.sit) } }
            return hunt == .pounce ? vx : nil
        }
        huntTime += dt
        still = preyMoving ? 0 : still + dt
        let dx = q.x - x
        func to(_ h: Hunt) { hunt = h; huntTime = 0 }
        func quit(_ wait: Double) { hunt = .none; bored = wait; pounces = 0; perform(Bool.random() ? .lick : .sit) } // pretend not to care
        switch hunt {
        case .none:
            guard bored == 0, preyMoving, abs(dx) < 230, q.y < 140, height == 0, action != .nap || abs(dx) < 90 else { return nil }
            perform(.idle); to(.watch); pounces = 0
            return 0
        case .watch:
            if still > 5 { quit(8); return 0 }
            if huntTime > (pounces == 0 ? 0.7 : 1.3) { to(abs(dx) > 42 ? .stalk : .wiggle) }
            return 0
        case .stalk:
            if still > 6 || huntTime > 9 { quit(10); return 0 }
            if abs(dx) < 40 { to(.wiggle); return 0 }
            return (abs(dx) > 120 ? 78 : 24) * (dx > 0 ? 1 : -1)
        case .wiggle:
            if abs(dx) > 90 { to(.stalk); return 0 }
            if huntTime > 0.8 {
                let up = max(9, min(52, q.y - 16))
                vy = (2 * 520 * up).squareRoot(); squashV = 2.4
                vx = max(-150, min(150, dx / (vy / 520))); dir = dx > 0 ? 1 : -1
                to(.pounce)
            }
            return 0
        case .pounce:
            if height == 0 && huntTime > 0.1 {
                pounces += 1; vx *= 0.35
                if pounces >= 4 && Double.random(in: 0...1) < 0.5 { quit(.random(in: 15...30)) } else { to(.watch) }
                return 0
            }
            return vx
        }
    }

    /// Everything the eye can see, in pixels; skip the redraw if it barely changed
    func visible(_ px: Double) -> [Double] {
        let w = Vec(x: x, y: height), p = pose
        var pts = (0..<4).map { paw($0).at } + [chest, rump, head(Vec()), head(Vec(x: 10, y: 0))]
        pts += tail.p.map { $0 - w }
        var out: [Double] = []
        for q in pts { out.append(q.x * px); out.append(q.y * px) }
        out += [p.yaw * 20, p.headYaw * 14, p.eye * 6, p.happy * 6, p.tongue * 5, p.pitch * 3, earLift * 12, breath * 0.4, carrying ? 9 : 0,
                max(0, sin(time * 0.9 + 1) - 0.95) * sin(time * 30) * 20]
        return out
    }

    private func stepTail(_ dt: Double) {
        let speed = min(1, abs(vx) / 110), root = tailRoot + Vec(x: x, y: height)
        var rest: [Vec] = []
        for i in tail.len.indices {
            let k = Double(i)
            var a: Double, sway: Double
            if kind == .dog {
                a = mix(0.95, 0.4, speed) + k * 0.3 - pose.lie * 0.75
                sway = sin(time * 15 - k * 0.75) * pose.wag * 0.62
            } else {
                a = mix(0.45, 0.12, speed) + k * mix(0.3, 0.07, speed) - pose.lie * (0.4 + k * 0.28) - pose.sit * (0.5 + k * 0.12)
                a += sin(time * 1.9 - k * 0.75) * 0.24 * (0.4 + pose.wag) // slow wave travelling from the root to the tip
                sway = 0
            }
            var d = Vec(x: -back * cos(a) + sway, y: sin(a))
            let ground = 1.7 - (tail.p[i].y - height) // don't go below the ground
            d.y = max(d.y, min(0.9, ground / tail.len[i]))
            rest.append(d * (1 / max(d.length, 0.2)))
        }
        if !started { tail.reset(root: root, rest: rest) }
        tail.step(root: root, rest: rest, stiffness: kind == .dog ? 420 : 170, damping: kind == .dog ? 15 : 10, dt: dt)
    }

    var isLively: Bool { abs(vx) > 2 || height > 0 || goal != nil || hunt != .none || [.spin, .hop, .happy, .lick, .stretch].contains(action) || actionTime < 0.8 }

    // MARK: Skeleton

    /// Gaits blend continuously with speed: walk (four-beat) → trot (diagonal) → gallop (front and hind pairs)
    private var trot: Double { smooth(20, 42, abs(vx)) }
    var gallop: Double { smooth(66, 100, abs(vx)) }
    var stride: Double { 8.5 + abs(vx) * 0.165 }
    private var duty: Double { mix(mix(0.66, 0.5, trot), 0.36, gallop) }
    private var moving: Double { action == .spin && abs(vx) < 6 ? 0.7 : smooth(1, 12, abs(vx)) }

    var theta: Double { pose.yaw * 0.95 }
    var headTheta: Double { pose.headYaw * 0.95 }
    var breath: Double { sin(time * (pose.lie > 0.5 ? 1.7 : 2.6)) }

    private func wave(_ at: Double) -> Double { sin((phase - at) * 2 * .pi) }
    /// The spine stretches and contracts in a gallop
    private var stretch: Double { 1 + gallop * 0.15 * cos((phase - 0.42) * 2 * .pi) }
    private var step: Double { moving * (1 - gallop) * mix(0.35, 0.8, trot) * cos((phase * 2 + 0.1) * 2 * .pi) }

    var chest: Vec {
        let p = pose
        var c = Vec(x: p.yaw * 8 * stretch, y: 13 + step + gallop * 2.1 * wave(0.05) - p.crouch * 3.6 + breath * 0.15)
        c = mix(c, Vec(x: p.yaw * 4.6, y: 14.6 + breath * 0.2), p.sit)
        c = mix(c, Vec(x: p.yaw * 8.5, y: 6.5 + breath * 0.25), p.lie * p.lie) // the rump settles first, the chest follows
        return mix(c, Vec(x: p.yaw * 9.5, y: 7.2), p.bow)
    }
    var rump: Vec {
        let p = pose
        var c = Vec(x: -p.yaw * 8 * stretch, y: 12.7 - step * 0.7 + gallop * 2.1 * wave(0.5) - p.crouch * 4.4)
        c.x += sin(time * 21) * 1.3 * p.wiggle; c.y += cos(time * 21) * 0.4 * p.wiggle // wiggle before pouncing
        c = mix(c, Vec(x: -p.yaw * 5.4, y: 7.3), p.sit)
        c = mix(c, Vec(x: -p.yaw * 8.5, y: 6.7 + breath * 0.25), min(1, p.lie * 1.25))
        return mix(c, Vec(x: -p.yaw * 7.5, y: 15.2), p.bow)
    }
    var tailRoot: Vec { rump + Vec(x: -pose.yaw * 5.6, y: 2.6) }
    private var headAnchor: Vec {
        let p = pose, up = mix(mix(11.6, 5.2, p.lie), 9.5, p.bow) - gallop * 2.6 - p.lick * 0.8
        return chest + Vec(x: p.yaw * (4.4 + gallop * 2) + p.headYaw * 1.6, y: up)
    }
    func head(_ q: Vec) -> Vec {
        let a = -pose.tilt, c = cos(a), s = sin(a)
        return Vec(x: headX, y: headY) + Vec(x: q.x * c - q.y * s, y: q.x * s + q.y * c)
    }

    private func cycle(_ i: Int) -> Double {
        // front left, front right, hind left, hind right
        let walk = [0.75, 0.25, 0, 0.5][i], tr = [0.5, 0, 0, 0.5][i], run = [0.5, 0.4, 0, 0.9][i]
        let k = phase + mix(mix(walk, tr, trot), run, gallop)
        return k - floor(k)
    }
    func planted(_ i: Int) -> Bool { cycle(i) < duty }

    /// Paw position and ankle flex (0 flat, 1 folded back)
    func paw(_ i: Int) -> (at: Vec, flex: Double) {
        let front = i < 2, s = i % 2 == 0 ? -1.0 : 1.0, p = pose, w = s * 3.3 * cos(theta)
        let base = (front ? 1.0 : -1) * p.yaw * 8, k = cycle(i), a = stride * duty / 2
        let f = max(-1, min(1, p.yaw * 1.06))
        var g = Vec(x: base + w, y: 0), flex = 0.0
        if k < duty { g.x += f * a * (1 - 2 * k / duty) * moving } else {
            let u = (k - duty) / (1 - duty), e = u * u * (3 - 2 * u)
            g.x += f * a * (2 * e - 1) * moving
            g.y = pow(sin(pow(u, 0.8) * .pi), 1.2) * mix(mix(2.2, 3.2, trot), 5, gallop) * moving // quick lift, gentle landing
            flex = sin(min(1, u * 1.35) * .pi) * moving
        }
        // In the air: legs push out on the way up and reach forward on the way down
        if height > 0 { g.x += f * (front ? 2.5 : -3) * min(1, height / 6) * (vy > 0 ? 1 : 0.4); g.y += min(3, height * 0.3); flex = 0.5 }
        g = mix(g, Vec(x: (front ? chest : rump).x + w * 1.3 + p.yaw * (front ? 1.2 : 5.5), y: 0), p.sit)
        g = mix(g, Vec(x: (front ? chest : rump).x + w + p.yaw * (front ? 9 : 4.5), y: 0.3), p.lie)
        if front { g = mix(g, Vec(x: chest.x + w + p.yaw * 8, y: 0), p.bow) }
        if i == (p.headYaw >= 0 ? 0 : 1), p.swat > 0.01, let q = prey { // bat at it with a paw
            let s = 0.5 + 0.5 * sin(time * 15), reach = Vec(x: q.x - x, y: q.y - height) - chest
            g = mix(g, chest + reach * (min(15, reach.length) / max(reach.length, 1)) * (0.55 + 0.45 * s), p.swat); flex = mix(flex, 0.6, p.swat)
        }
        if i == 1 {
            let stroke = mix(sin(time * 8.5) * 0.9, sin(time * 7) * 2, p.wipe)
            let mouth = head(Vec(x: 2 + p.headYaw * 4, y: -6.2 + stroke)), brow = head(Vec(x: 6.5 + p.headYaw * 2, y: 1.5 + stroke))
            g = mix(g, mix(mouth, brow, p.wipe), p.lick); flex = mix(flex, 1, p.lick)
        }
        return (g, flex)
    }
}

final class PetRenderer {
    static let size = CGSize(width: 84, height: 66), origin = Vec(x: 42, y: 8)
    private let base: ElfRenderer, kind: PetKind
    private var ctx: CGContext { base.ctx }
    private let fur: [CGColor], line: CGColor, patch: [CGColor], far: CGColor, iris: CGColor, collar: CGColor

    init(pixelsPerUnit: Double, kind: PetKind) {
        self.kind = kind
        base = ElfRenderer(pixelsPerUnit: pixelsPerUnit, size: Self.size)
        if kind == .dog {
            fur = [rgb(0xFFFCF5), rgb(0xEBDCC8)]; line = rgb(0x8D6A4C, 0.6); patch = [rgb(0xD9965A), rgb(0xAC6733)]
            far = rgb(0xD9C6AE); iris = rgb(0x5B3A26); collar = rgb(0xE5505F)
        } else {
            fur = [rgb(0xC9D0DE), rgb(0x97A1B8)]; line = rgb(0x525C78, 0.6); patch = [rgb(0x7A859F), rgb(0x66718D)]
            far = rgb(0x8791A9); iris = rgb(0x4FA3D8); collar = rgb(0xF58DB4)
        }
    }

    func render(_ p: Pet) -> CGImage? {
        ctx.clear(CGRect(x: 0, y: 0, width: ctx.width, height: ctx.height))
        ctx.saveGState()
        ctx.scaleBy(x: base.pixel, y: base.pixel)
        ctx.translateBy(x: Self.origin.x, y: Self.origin.y)
        draw(p)
        ctx.restoreGState()
        return ctx.makeImage()
    }

    private func draw(_ p: Pet) {
        let farSide = p.pose.yaw >= 0 ? 1 : 0, nearSide = 1 - farSide
        tail(p)
        leg(p, 2 + farSide, true); leg(p, farSide, true)
        body(p)
        leg(p, 2 + nearSide, false)
        let licking = p.pose.lick > 0.3
        if !(licking && nearSide == 1) { leg(p, nearSide, false) }
        neck(p)
        head(p)
        if licking { leg(p, 1, false) }
    }

    private func tail(_ p: Pet) {
        let w = Vec(x: p.x, y: p.height), c = p.tail.p.map { $0 - w }
        if kind == .dog {
            let shape = base.tube(c, widths: [2.3, 2.7, 2.4, 1.1])
            base.fill(shape, patch, from: c[0], to: c[3], line: line, width: 0.7)
            base.dot(c[3] + (c[2] - c[3]) * 0.15, 1.7, 1.7, fur[0])
        } else {
            base.fill(base.tube(c, widths: [2, 2.1, 2.1, 2, 1.9, 1.3]), [fur[1], patch[0]], from: c[2], to: c[5], line: line, width: 0.7)
        }
    }

    /// Jointed legs that taper: front is shoulder, elbow, wrist, paw; hind is hip, knee (forward), hock (back), paw
    private func leg(_ p: Pet, _ i: Int, _ isFar: Bool) {
        let front = i < 2, s = i % 2 == 0 ? -1.0 : 1.0, root = front ? p.chest : p.rump, (f, flex) = p.paw(i), y = p.pose.yaw
        let top = root + Vec(x: s * 3 * cos(p.theta) + (front ? 0 : y * 0.8), y: front ? -0.5 : 0.5)
        let ankle = f + Vec(x: -y * flex * 1.6, y: 2 + flex * 0.8), short = max(0, 11 - (top - ankle).length) * 0.32
        let up = mix(top, ankle, 0.42), low = mix(top, ankle, 0.76)
        let pts: [Vec], widths: [Double]
        if front {
            pts = [top, up + Vec(x: -y * (0.7 + short), y: 0), low + Vec(x: y * (0.3 + short * 0.4), y: 0), ankle]
            widths = [3.1, 2.7, 2.2, 2.1]
        } else {
            pts = [top, up + Vec(x: y * (1.5 + short), y: 0), low + Vec(x: -y * (1.5 + short * 0.5), y: 0.3), ankle]
            widths = [4, 3.5, 2.2, 2.1]
        }
        let shape = base.tube(pts, widths: widths)
        if isFar { base.fill(shape, [far, far], from: top, to: ankle, line: line, width: 0.65) } else {
            // The top fades into the body and only the exposed part is outlined, so the leg looks attached
            let blend = [fur[1].copy(alpha: 0)!, fur[1].copy(alpha: 0.9)!, fur[1], fur[1]]
            base.fill(shape, blend, from: top, to: mix(top, ankle, 1.05))
            ctx.saveGState()
            ctx.clip(to: CGRect(x: -60, y: -20, width: 120, height: 20 + max(root.y - 4.2, 2.5)))
            base.stroke(shape, line, 0.65)
            ctx.restoreGState()
        }
        ctx.saveGState() // the paw folds with the ankle
        ctx.translateBy(x: f.x + y * 0.8, y: f.y + 1.8)
        ctx.rotate(by: -flex * 0.75 * (y >= 0 ? 1 : -1) * min(1, abs(y) * 1.5))
        base.dot(Vec(), 3.1, 2.2, line); base.dot(Vec(), 2.6, 1.75, isFar ? fur[1] : rgb(0xFFFFFF))
        ctx.restoreGState()
    }

    private func body(_ p: Pet) {
        let c = p.chest, r = p.rump, spine = CGMutablePath()
        spine.move(to: r.cg)
        spine.addQuadCurve(to: (c + Vec(x: 0.01, y: 0)).cg, control: (mix(r, c, 0.5) + Vec(x: 0, y: 0.8 + p.gallop * 1.6 * cos((p.phase - 0.92) * 2 * .pi))).cg)
        let shape = spine.copy(strokingWithWidth: 13.6 + p.breath * 0.25, lineCap: .round, lineJoin: .round, miterLimit: 4)
        base.fill(shape, fur, from: Vec(x: 0, y: max(c.y, r.y) + 6), to: Vec(x: 0, y: min(c.y, r.y) - 6))
        ctx.saveGState()
        ctx.addPath(shape); ctx.clip()
        if kind == .dog {
            base.dot(r + Vec(x: p.pose.yaw * 2, y: 4), 6.5, 5.5, patch[0]) // patch on the back
        } else {
            for k in [0.12, 0.4, 0.68] { // tabby stripes
                let a = mix(r, c, k), st = CGMutablePath()
                st.move(to: (a + Vec(x: 0, y: 7.5)).cg); st.addQuadCurve(to: (a + Vec(x: -p.pose.yaw * 1.2, y: 1)).cg, control: (a + Vec(x: p.pose.yaw * 1.4, y: 4)).cg)
                base.stroke(st, patch[0], 1.9)
            }
            base.dot(c + Vec(x: p.pose.yaw * 5, y: -3), 5, 5.5, rgb(0xFFFFFF, 0.9))
        }
        ctx.restoreGState()
        base.stroke(spineOutline(shape), line, 0.75)
    }
    private func spineOutline(_ p: CGPath) -> CGPath { p.normalized() } // drop the inner lines left by stroke expansion

    private func neck(_ p: Pet) {
        let a = mix(p.chest, p.head(Vec()), 0.42) + Vec(x: p.pose.yaw * 0.8, y: 0), q = CGMutablePath()
        q.move(to: (a + Vec(x: -5.6, y: 1.2)).cg); q.addQuadCurve(to: (a + Vec(x: 5.6, y: 1.2)).cg, control: (a + Vec(x: 0, y: -2.6)).cg)
        base.stroke(q, rgb(0x7A2338, 0.5), 3.4); base.stroke(q, collar, 2.5)
        let b = a + Vec(x: p.pose.yaw * 2.5, y: -2.4)
        base.dot(b, 1.9, 1.9, rgb(0xB9801F)); base.dot(b, 1.5, 1.5, rgb(0xFFD55E)); base.dot(b + Vec(x: -0.4, y: 0.5), 0.5, 0.45, rgb(0xFFFFFF))
    }

    private func head(_ p: Pet) {
        let o = p.pose
        func h(_ x: Double, _ y: Double) -> Vec { p.head(Vec(x: x, y: y)) }
        func on(_ a: Double, _ v: Double) -> Vec { h(9.6 * sin(a + p.headTheta * 0.6), v + o.pitch * 1.2) }
        if kind == .cat { for s in [-1.0, 1.0] { catEar(p, s) } }
        // In profile the far floppy ear goes behind the head so it doesn't cover the eye
        let hiddenEar = abs(o.headYaw) > 0.3 ? (o.headYaw > 0 ? 1.0 : -1.0) : 0
        if kind == .dog && hiddenEar != 0 { dogEar(p, hiddenEar) }
        let skull = CGMutablePath()
        skull.move(to: h(0, 9.4).cg)
        skull.addCurve(to: h(10.6, -1).cg, control1: h(6.5, 9.4).cg, control2: h(10.8, 5).cg)
        skull.addCurve(to: h(o.headYaw * 1.5, -8.6).cg, control1: h(10.4, -6).cg, control2: h(5.5, -8.6).cg)
        skull.addCurve(to: h(-10.6, -1).cg, control1: h(-5.5, -8.6).cg, control2: h(-10.4, -6).cg)
        skull.addCurve(to: h(0, 9.4).cg, control1: h(-10.8, 5).cg, control2: h(-6.5, 9.4).cg)
        base.fill(skull, fur, from: h(-2, 7), to: h(2, -9), line: line, width: 0.75)
        ctx.saveGState()
        ctx.addPath(skull); ctx.clip()
        if kind == .dog {
            base.dot(on(0.62, 2.5), 5, 6.2, patch[0]) // patch around one eye
        } else {
            for x in [-2.8, 0, 2.8] { // forehead stripes
                let st = CGMutablePath()
                st.move(to: h(x * 1.1 + o.headYaw * 3, 10).cg); st.addLine(to: h(x * 0.8 + o.headYaw * 3.4, x == 0 ? 5 : 6).cg)
                base.stroke(st, patch[0], 1.5)
            }
        }
        base.dot(on(0, -4.4), 5.6, 4.2, rgb(0xFFFFFF, 0.95))
        for s in [-1.0, 1.0] { base.glow(on(s * 0.85, -2.6), 3, rgb(0xFF8FA0, 0.5)) }
        ctx.restoreGState()

        for s in [-1.0, 1.0] {
            let c = on(s * 0.5, 0.8), n = max(0.65, cos(s * 0.5 + p.headTheta * 0.6) + 0.1), open = o.eye * (1 - o.happy)
            if open < 0.3 {
                let a = CGMutablePath(), up = o.happy > 0.5 ? 2.6 : -1.6
                a.move(to: (c + Vec(x: -2 * n, y: 0)).cg); a.addQuadCurve(to: (c + Vec(x: 2 * n, y: 0)).cg, control: (c + Vec(x: 0, y: up)).cg)
                base.stroke(a, rgb(0x33262B), 1.1)
            } else {
                base.dot(c, 2.15 * n, 2.7 * open, rgb(0x2A2027))
                base.dot(c + Vec(x: 0, y: -0.8), 1.5 * n, 1.4 * open, iris)
                base.dot(c + Vec(x: -0.6, y: 1), 0.85, 0.9 * open, rgb(0xFFFFFF)); base.dot(c + Vec(x: 0.7, y: -0.9), 0.4, 0.4 * open, rgb(0xFFFFFF, 0.9))
            }
        }
        let m = on(0, -4)
        if o.tongue > 0.1 {
            let t = CGPath(roundedRect: CGRect(x: m.x - 1.3 + o.headYaw * 0.6, y: m.y - 1.2 - 3 * o.tongue, width: 2.6, height: 3 * o.tongue + 0.6), cornerWidth: 1.2, cornerHeight: min(1.2, 1.5 * o.tongue), transform: nil)
            ctx.addPath(t); ctx.setFillColor(rgb(0xFF7F93)); ctx.fillPath()
        }
        let w = CGMutablePath() // small "w" mouth
        w.move(to: (m + Vec(x: -2.4, y: -0.6)).cg)
        w.addQuadCurve(to: (m + Vec(x: 0, y: 0)).cg, control: (m + Vec(x: -1, y: -2)).cg)
        w.addQuadCurve(to: (m + Vec(x: 2.4, y: -0.6)).cg, control: (m + Vec(x: 1, y: -2)).cg)
        base.stroke(w, rgb(0x5A3A3A), 0.75)
        let nose = on(0.02, -2.4)
        base.dot(nose, kind == .dog ? 1.7 : 1.1, kind == .dog ? 1.25 : 0.8, kind == .dog ? rgb(0x35262A) : rgb(0xF0839B))
        if kind == .dog {
            base.dot(nose + Vec(x: -0.4, y: 0.4), 0.45, 0.3, rgb(0xFFFFFF, 0.8))
            for s in [-1.0, 1.0] where s != hiddenEar { dogEar(p, s) }
        } else {
            for s in [-1.0, 1.0] { for d in [-0.7, 0.9] { // whiskers
                let q = CGMutablePath(), a = on(s * 0.62, -3.6)
                q.move(to: a.cg); q.addLine(to: (a + Vec(x: s * 6, y: d * 1.4)).cg)
                base.stroke(q, rgb(0xFFFFFF, 0.8), 0.5)
            } }
        }
        if p.carrying { drawToy(ctx, at: (on(0, -5.4) + Vec(x: o.headYaw * 2.5, y: 0)).cg) }
    }

    private func catEar(_ p: Pet, _ s: Double) {
        let x = s * 6.4 * cos(p.headTheta) - p.pose.headYaw, tw = max(0, sin(p.time * 0.9 + s) - 0.95) * sin(p.time * 30) * 14
        func h(_ dx: Double, _ y: Double) -> CGPoint { p.head(Vec(x: x + s * dx, y: y)).cg }
        func ear(_ k: Double) -> CGPath {
            let q = CGMutablePath()
            q.move(to: h(-4.2 * k, 6)); q.addQuadCurve(to: h(2.4 + tw, 7 + 8.5 * k), control: h(-1.4 * k, 7 + 5 * k)); q.addQuadCurve(to: h(4.4 * k, 4), control: h(4.6 * k, 7 + 3 * k)); q.closeSubpath()
            return q
        }
        base.fill(ear(1), fur, from: Vec(x: 0, y: h(0, 15).y), to: Vec(x: 0, y: h(0, 4).y), line: line, width: 0.75)
        ctx.addPath(ear(0.58)); ctx.setFillColor(rgb(0xF7A9BC)); ctx.fillPath()
    }

    private func dogEar(_ p: Pet, _ s: Double) {
        let x = 9.2 * sin(s * 1.5 + p.headTheta * 0.55), lift = max(-0.25, min(1.3, p.earLift))
        ctx.saveGState()
        let o = p.head(Vec(x: x, y: 6))
        ctx.translateBy(x: o.x, y: o.y)
        ctx.rotate(by: s * (0.28 + lift * 0.9) - p.pose.tilt)
        let q = CGMutablePath() // floppy ear
        q.move(to: CGPoint(x: -2.4, y: 1.4))
        q.addCurve(to: CGPoint(x: 0, y: -11), control1: CGPoint(x: -4.6, y: -4), control2: CGPoint(x: -4, y: -11))
        q.addCurve(to: CGPoint(x: 2.4, y: 1.4), control1: CGPoint(x: 4, y: -11), control2: CGPoint(x: 4.6, y: -4))
        q.addQuadCurve(to: CGPoint(x: -2.4, y: 1.4), control: CGPoint(x: 0, y: 3))
        base.fill(q, patch, from: Vec(x: 0, y: 1), to: Vec(x: 0, y: -11), line: rgb(0x6B3C1C, 0.6), width: 0.75)
        ctx.restoreGState()
    }
}

/// The puppy's red toy ball
func drawToy(_ c: CGContext, at p: CGPoint) {
    let r = 3.1
    c.saveGState()
    c.addEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)); c.clip()
    c.drawRadialGradient(Palette.gradient([rgb(0xFF9A8A), rgb(0xDE3B4E)]), startCenter: CGPoint(x: p.x - 1, y: p.y + 1.2), startRadius: 0, endCenter: p, endRadius: r * 1.2, options: [.drawsAfterEndLocation])
    c.setStrokeColor(rgb(0xFFFFFF, 0.9)); c.setLineWidth(0.9)
    c.move(to: CGPoint(x: p.x - r, y: p.y - 0.6)); c.addQuadCurve(to: CGPoint(x: p.x + r, y: p.y + 0.4), control: CGPoint(x: p.x, y: p.y - 1.8)); c.strokePath()
    c.restoreGState()
}
