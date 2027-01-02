import Foundation

/// What a character wears for the weather. Species keep their own hats, hair and colours underneath.
struct Outfit: Equatable {
    enum Coat { case rain, puffer, tee, pajamas, floral }
    var coat: Coat?
    var boots = false, mittens = false, shades = false, flower = false, lantern = false, wreath = false

    init(_ w: Weather, _ s: Species) {
        guard s != .worker else { return } // on duty, in uniform
        switch w {
        case .rain, .storm: coat = .rain; boots = true
        case .snow: coat = .puffer; mittens = true
        case .sunny: coat = .tee; shades = true
        case .starry: coat = .pajamas
        case .blossom: flower = true
        case .spring: coat = .floral; wreath = true
        case .fog: lantern = true
        case .wind, .none: break
        }
    }
}

/// The small human things: mishaps, being cold, hot, tired or out of breath, and how people hold themselves
extension Elf {
    enum Event { case puff, sweat, splash, stars, drops, seeds, love }

    /// On the ground after a slip or a trip; nobody should ask anything of them now
    var isDown: Bool { action == .slip || action == .trip }
    /// One hand is taken by the umbrella or the lantern
    var isCarrying: Bool { pose.umbrella > 0.4 || pose.lamp > 0.4 }
    var spare: Int { isCarrying ? 0 : frontArm }

    /// What the weather makes people do, with weights
    static func moves(for w: Weather) -> [(Action, Double)] {
        switch w {
        case .snow: [(.shiver, 14)]
        case .rain: [(.stomp, 15), (.shiver, 5)]
        case .storm: [(.shiver, 14), (.stomp, 5)]
        case .wind: [(.brace, 28)]
        case .blossom: [(.sneeze, 12)]
        case .spring: [(.water, 20), (.sniff, 18), (.blow, 14), (.sneeze, 3)]
        case .fog: [(.peek, 20)]
        case .sunny: [(.wipe, 13), (.fan, 13), (.yawn, 5)]
        case .starry: [(.point, 18), (.yawn, 16)]
        case .none: []
        }
    }

    /// Chance per second of losing one's footing
    private var hazard: Double {
        let fast = action == .run
        switch weather {
        case .rain: return fast ? 0.14 : 0.028
        case .storm: return fast ? 0.18 : 0.035
        case .snow: return fast ? 0.05 : 0.008
        case .fog: return fast ? 0.06 : 0.014
        case .wind: return fast ? 0.03 : 0.005
        default: return fast ? 0.008 : 0.0008
        }
    }

    func riskFalling(_ dt: Double) {
        guard !controlled, height == 0, action == .walk || action == .run, abs(vx) > 12, x > minX + 45, x < maxX - 45, Double.random(in: 0...1) < hazard * dt else { return }
        let slippery = weather.isWet || weather == .snow, r = Double.random(in: 0...1)
        perform(r < 0.3 ? .wobble : slippery && r < 0.85 ? .slip : .trip)
    }

    /// Puts a hand somewhere (character space)
    func hold(_ i: Int, _ p: Vec) { if !(i == 1 && isCarrying) { gripTo[i] = p } }

    private func bell(_ t: Double, _ a: Double, _ b: Double) -> Double { t <= a || t >= b ? 0 : pow(sin((t - a) / (b - a) * .pi), 0.7) }
    private func ease(_ t: Double, _ a: Double, _ b: Double) -> Double { let c = max(0, min(1, (t - a) / (b - a))); return c * c * (3 - 2 * c) }
    private func once(_ at: Double, _ dt: Double) -> Bool { actionTime >= at && actionTime - dt < at }

    func move(_ t: inout Pose, _ targetV: inout Double, _ dt: Double) {
        let a = actionTime, h = spare, s = side(h)
        switch action {
        case .slip:
            t.umbrella = 0; t.lamp = 0; t.yaw = 0.6 * dir; t.gait = 0
            targetV = a < 0.5 ? vx * 0.97 : 0
            if a < 0.5 { // the feet shoot forward, arms grab at the air
                t.skid = 1; t.flinch = 1; t.lean = -0.55 * dir; t.mouth = 0.9; t.eyeOpen = 1; t.air = 0.25; t.pitch = 0.5
                if a > 0.34 { t.down = 1 }
            } else if upAt == nil {
                t.down = 1; t.lean = -0.3 * dir + 0.06 * sin(a * 3); t.headTilt = sin(a * 9) * 0.16 * max(0, 1.5 - a)
                t.eyeOpen = a < 1 ? 0 : 1; t.mouth = a < 0.9 ? 0.5 : 0; t.sad = a < 1.6 ? 1 : 0.5; t.pitch = a > 1.3 ? -0.4 : 0.1
                if a > 1.3 { hold(frontArm, head(Vec(x: dir * 18, y: 9 + sin(a * 9) * 1.4))) } // rubs the head
                if a > (helpComing ? 5 : 2.3) { upAt = a }
            } else { rise(&t) }
            if once(0.5, dt) { squashV = -4.6; onEvent?(.splash) }
            if once(0.75, dt) { onEvent?(.stars) }
        case .trip:
            t.umbrella = 0; t.lamp = 0; t.yaw = 0.95 * dir
            targetV = a < 0.5 ? vx * 0.97 : 0
            if a < 0.34 { // a few hurried steps that don't help
                t.lean = 0.5 * dir; t.gait = 1; t.run = 0.7; t.flinch = 1; t.mouth = 0.9
            } else if upAt == nil {
                t.slide = 1; t.stretch = 1; t.mouth = a < 0.8 ? 0.6 : 0; t.eyeOpen = a < 1.3 ? 0 : 1
                t.headTilt = a < 1.25 ? 0.1 * dir : -0.7 * dir; t.sad = a > 1.25 ? 0.7 : 0 // lifts the head and looks up
                if a > (helpComing ? 5 : 2.2) { upAt = a }
            } else { rise(&t) }
            if once(0.55, dt) { squashV = -3.4; onEvent?(.splash) }
            if once(0.9, dt) { onEvent?(.stars) }
        case .wobble: // nearly
            let k = max(0, 1 - a / 1.15)
            t.yaw = 0.5 * dir; t.skid = k * (0.4 + 0.5 * sin(a * 11)); t.lean = sin(a * 9 + 2.6) * 0.42 * k * dir; t.flinch = 0; t.mouth = 0.8 * k; t.crouch = 0.6 * k
            for i in 0...1 where a < 1.1 { let w = a * 13 + Double(i) * .pi; hold(i, shoulder(i) + Vec(x: side(i) * (10 + 2.5 * cos(w)), y: 3 + 8 * sin(w))) } // windmills
            if a > 1.2 { t.happy = 1; t.mouth = 0.25; t.lean = 0; hold(h, head(Vec(x: s * mix(14, 20, ease(a, 1.3, 1.8)), y: mix(11, 6, ease(a, 1.3, 1.8))))) }
            if once(1.35, dt) { onEvent?(.sweat) }
        case .dust: // brushes off, then checks whether anybody saw that
            t.yaw = 0.3 * dir
            if a < 1 {
                for i in 0...1 { hold(i, hip + Vec(x: side(i) * (10 + 1.8 * sin(a * 21 + Double(i))), y: 1 + 1.2 * cos(a * 21))) }
                t.gaze = -0.9 * dir; t.pitch = -0.7; t.lean = 0.12 * dir
            } else {
                t.gaze = (a < 1.5 ? 0.8 : -0.6) * dir; t.lookX = t.gaze; t.eyeOpen = 1
                hold(h, head(Vec(x: s * (17 + sin(a * 17)), y: 4 + sin(a * 17) * 1.4))); t.headTilt = -0.09 * s; t.happy = a > 1.9 ? 1 : 0; t.mouth = a > 1.9 ? 0.35 : 0
            }
        case .pant:
            let out = ease(a, 1.6, 2.1)
            t.yaw = 0.45 * dir; t.lean = 0.34 * dir * (1 - out); t.crouch = 0.9 * (1 - out); t.pitch = -0.4 + 0.7 * out
            t.mouth = (0.45 + 0.3 * sin(breath * 2)) * (1 - out * 0.6); t.eyeOpen = 0.75
            if a < 1.7 { for i in 0...1 { hold(i, hip + Vec(x: side(i) * 5 * cos(theta) + 5 * dir, y: -6.5)) } } // hands on the knees
            else { hold(h, head(Vec(x: s * mix(14, 20, ease(a, 1.9, 2.5)), y: mix(11, 6, ease(a, 1.9, 2.5))))); t.happy = a > 2.3 ? 1 : 0 }
            if once(0.4, dt) || once(1.15, dt) { onEvent?(.puff) }
            if once(2.2, dt) { onEvent?(.sweat) }
        case .yawn:
            let k = bell(a, 0.15, 2)
            t.yaw = 0.2 * dir; t.mouth = k; t.eyeOpen = k > 0.3 ? 0 : 0.7; t.pitch = 0.6 * k; t.headTilt = 0.1 * k * s
            if a > 0.25, a < 1.9 { hold(h, head(Vec(x: face * 7 + s * 5, y: -12.5))) }
        case .scratch:
            t.yaw = 0.15 * dir; t.gaze = -0.3 * s; t.pitch = 0.5; t.headTilt = 0.1 * s; t.lookX = -0.4 * s
            hold(h, head(Vec(x: s * (18 + sin(a * 19) * 1.3), y: 4 + cos(a * 19) * 1.5)))
        case .think:
            t.yaw = 0.25 * dir; t.pitch = 0.45; t.gaze = 0.35 * s; t.lookX = 0.7 * s; t.headTilt = -0.08 * s + sin(a * 1.2) * 0.03
            hold(h, head(Vec(x: face * 5 + s * 3.5, y: -16 + sin(a * 5) * 0.5)))
            hold(1 - h, torso(Vec(x: s * 4, y: 8)))
        case .shiver:
            let shake = sin(a * 44) * 0.03
            t.yaw = 0.15 * dir; t.lean = shake; t.headTilt = -shake * 1.5; t.crouch = 0.55; t.eyeOpen = 0.7; t.sad = 0.5
            if a < 1.5 { // rubs the upper arms
                for i in 0...1 { hold(i, torso(Vec(x: -side(i) * 6, y: 11.5 + side(i) + 1.8 * sin(a * 15)))) }
            } else { // breathes into the hands
                for i in 0...1 { hold(i, head(Vec(x: face * 6 + side(i) * (3.4 + 0.8 * sin(a * 18)), y: -15.5))) }
                t.mouth = 0.3; t.pitch = -0.3; t.eyeOpen = 0
            }
            if once(1.9, dt) || once(2.5, dt) { onEvent?(.puff) }
        case .sneeze:
            if a < 0.95 { // ah ... ah ...
                let k = a / 0.95, hitch = a < 0.5 ? sin(a * 2 * .pi) : 1
                t.pitch = 1.1 * k * hitch; t.mouth = 0.25 + 0.6 * k * hitch; t.eyeOpen = 1 - 0.75 * k; t.lean = -0.16 * dir * k; t.stretch = 0; t.yaw = 0.45 * dir; t.sad = 0.6
                hold(h, head(Vec(x: face * 9 + s * 7, y: mix(-16, -11, k))))
            } else if a < 1.35 { // choo!
                t.lean = 0.46 * dir; t.pitch = -1; t.eyeOpen = 0; t.mouth = 0.7; t.crouch = 0.9; t.yaw = 0.6 * dir
                hold(h, head(Vec(x: face * 9 + s * 3, y: -11)))
            } else { // rubs the nose
                t.yaw = 0.25 * dir; t.eyeOpen = a < 1.6 ? 0.5 : 1; t.happy = a > 2 ? 1 : 0
                hold(h, head(Vec(x: face * 9 + s * 2 + sin(a * 16) * 1.4, y: -9)))
            }
            if once(0.95, dt) { squashV = -2.6; headKick(); onEvent?(.puff) }
        case .wipe:
            let k = ease(a, 0.35, 1.05)
            t.yaw = 0.15 * dir; t.eyeOpen = a < 1.1 ? 0 : 1; t.pitch = 0.3; t.headTilt = 0.07 * s * (1 - k); t.mouth = a > 1 ? 0.35 : 0.1; t.happy = a > 1.4 ? 1 : 0
            if a < 1.25 { hold(h, head(Vec(x: mix(12, 20.5, k) * s, y: mix(12, 4, k)))) } else if a < 1.6 { hold(h, shoulder(h) + Vec(x: s * 13, y: -5)) } // and flicks it away
            if once(1.05, dt) { onEvent?(.sweat) }
        case .fan:
            t.yaw = 0.1 * dir; t.eyeOpen = 0.55; t.mouth = 0.4; t.pitch = 0.4; t.headTilt = 0.06 * s + sin(a * 1.5) * 0.04; t.lean = -0.04 * s
            hold(h, head(Vec(x: s * (17 + 2.4 * sin(a * 19)), y: -10 + 1.5 * cos(a * 19))))
            hold(1 - h, torso(Vec(x: -s * 4, y: 17 + sin(a * 9) * 0.8))) // airs the collar
        case .brace: // leans into the gusts from the left and gives way a little
            let surge = max(0, sin(a * 2.4))
            t.yaw = -0.7; t.lean = -0.2 - 0.14 * surge; t.crouch = 0.45 + 0.3 * surge; t.eyeOpen = surge > 0.6 ? 0.25 : 0.6; t.pitch = -0.35; t.sad = 0.4
            targetV = surge > 0.75 ? 20 : a > 1.4 && surge == 0 ? -13 : 0; t.gait = min(0.7, abs(vx) / 16)
            hold(1, head(Vec(x: 18, y: 12))) // keeps the hat, or the hair, in place
            hold(0, shoulder(0) + Vec(x: -10, y: 5 + surge * 3))
        case .stomp: // jumps into the puddle with both feet, twice
            t.happy = 1; t.mouth = 0.7; t.yaw = 0.25 * dir; t.crouch = airborne ? 0 : 0.8; t.air = airborne ? 0.7 : 0
            if !isCarrying { t.cheer = airborne ? 0.8 : 0.2 }
            if !airborne, once(0.2, dt) || once(1.05, dt) { vy = 128; airborne = true; squashV = 3 }
        case .point:
            let up = a > 0.45 && a < 2.7
            t.yaw = 0.35 * s; t.gaze = 0.25 * s; t.pitch = 1; t.lookX = 0.5 * s; t.mouth = up ? 0.4 : 0.1; t.lean = -0.05 * s
            if up { hold(h, shoulder(h) + Vec(x: s * (16 + sin(a * 2)), y: 9 + sin(a * 2.6) * 1.2)) }
        case .water: // gives the flowers a drink, walking the can along the row
            let pour = a > 0.7 && a < 3.3, d = dir
            t.yaw = 0.65 * d; t.gaze = 0.15 * d; t.pitch = -0.55; t.lean = (pour ? 0.16 : 0.04) * d; t.crouch = pour ? 0.35 : 0.1; t.happy = a > 2 ? 1 : 0; t.mouth = 0.2
            hold(frontArm, shoulder(frontArm) + Vec(x: d * (12 + sin(a * 2.3)), y: pour ? 0.5 : -4))
            if pour, Int(a * 4) != Int((a - dt) * 4) { onEvent?(.drops) }
        case .sniff: // bends down to a flower
            let low = ease(a, 0.1, 0.7) * (1 - ease(a, 2.1, 2.7)), whiff = max(0, sin((a - 0.8) * 4.2))
            t.yaw = 0.6 * dir; t.lean = 0.5 * dir * low; t.crouch = 1.5 * low; t.pitch = -0.5 * low + 0.35 * whiff * low; t.eyeOpen = low > 0.8 ? 0 : 1
            t.happy = a > 2 ? 1 : 0; t.mouth = a > 2.2 ? 0.5 : 0; t.headTilt = 0.1 * dir * low
            if low > 0.3 { for i in 0...1 { hold(i, hip + Vec(x: -dir * 7 + side(i) * 3, y: 2)) } } // hands behind the back
            if once(2.3, dt) { onEvent?(.love) }
        case .blow: // a wish on a dandelion
            t.yaw = 0.75 * dir; t.gaze = 0.2 * dir
            hold(frontArm, head(Vec(x: dir * 22, y: -17)))
            if a < 1.3 { let k = ease(a, 0.5, 1.2); t.pitch = 0.4 * k; t.lean = -0.1 * dir * k; t.eyeOpen = k > 0.3 ? 0 : 1; t.stretch = 0 } // deep breath, eyes shut
            else if a < 2.1 { t.lean = 0.16 * dir; t.mouth = 0.28; t.pitch = 0.1; t.eyeOpen = 0.8 }
            else { t.pitch = 0.8; t.happy = a > 2.5 ? 1 : 0; t.mouth = 0.4; t.gaze = 0.3 * dir } // and follows them with the eyes
            if once(1.4, dt) || once(1.75, dt) { onEvent?(.seeds) }
        case .hold: // the strings in one hand, looking up as the balloons fill and begin to pull
            let u = ease(actionTime, 0.1, 1)
            t.umbrella = 0; t.pitch = 0.7; t.yaw = 0.15 * dir; t.happy = actionTime > 0.6 ? 1 : 0; t.mouth = 0.4
            hold(1, shoulder(1) + Vec(x: 14, y: 5 + 5 * u)) // beside the head, not across the face
            t.lean = 0.05 * u * sin(actionTime * 5)
        case .float: // hanging by one arm, the legs dangle and trail behind a little
            t.umbrella = 0; t.air = 0.35; t.pitch = 0.1 + 0.3 * sin(time * 0.7); t.yaw = max(-0.55, min(0.55, drift * 0.01)) + 0.25 * sin(time * 0.8)
            t.lean = max(-0.2, min(0.2, drift * 0.0022)) + sin(actionTime * 1.9) * 0.06
            t.happy = sin(time * 0.9) > -0.2 ? 1 : 0; t.mouth = 0.45; t.headTilt += 0.06 * sin(time * 1.3)
            if species != .dragon { hold(1, shoulder(1) + Vec(x: 13, y: 11)) }
            if sin(time * 0.8 + 1) > 0.45 { hold(0, shoulder(0) + Vec(x: -11 + sin(time * 11) * 2.4, y: 8)) } // waves to those below
        case .lend: // reaches down to somebody
            t.yaw = 0.7 * dir; t.crouch = 0.9 * (1 - ease(a, 0.9, 1.5)); t.lean = 0.24 * dir * (1 - ease(a, 0.9, 1.5)); t.pitch = -0.4; t.happy = a > 1.2 ? 1 : 0; t.mouth = 0.3
            hold(frontArm, shoulder(frontArm) + Vec(x: dir * 13, y: mix(-7, 0, ease(a, 0.9, 1.5))))
        default: break
        }
    }

    /// Back on their feet: weight forward, a push, and up
    private func rise(_ t: inout Pose) {
        let k = actionTime - (upAt ?? 0)
        t.yaw = 0.6 * dir; t.crouch = k < 0.45 ? 1.5 : 0.5; t.lean = (k < 0.45 ? 0.4 : 0.15) * dir; t.pitch = -0.4; t.mouth = 0.2
        t.down = 0; t.slide = 0
        if k < 0.4 { hold(frontArm, hip + Vec(x: dir * 9, y: -7)) }
        timer = k > 0.8 ? 0 : 1
    }

    /// Size of whatever is in their hands for a moment (watering can, dandelion): comes and goes softly
    var propSize: Double { action == .water ? ease(actionTime, 0, 0.3) * (1 - ease(actionTime, 3.6, 3.95)) : action == .blow ? ease(actionTime, 0, 0.3) * (1 - ease(actionTime, 2.8, 3.1)) : 0 }

    // MARK: How people stand and sit

    func relaxArms(_ t: inout Pose) {
        guard talkTo == nil, !controlled, faceTo == nil else { return }
        if action == .idle {
            switch habit {
            case 1: for i in 0...1 { hold(i, torso(Vec(x: side(i) * 9.5 * cos(theta), y: 6))) }                  // hands on the hips
            case 2 where species != .penguin && !isCarrying: for i in 0...1 { hold(i, torso(Vec(x: -side(i) * 5, y: 11 + side(i)))) } // arms folded
            case 3: hold(spare, torso(Vec(x: side(spare) * 9.5 * cos(theta), y: 6))); t.lean -= 0.03 * side(spare)
            default: break
            }
        } else if action == .sit {
            let h = spare, s = side(h)
            switch habit {
            case 1: for i in 0...1 { hold(i, hip + Vec(x: side(i) * 3, y: 4)) }                                     // hands in the lap
            case 2: for i in 0...1 { hold(i, hip + Vec(x: side(i) * 14, y: 0.5)) }; t.lean -= 0.1 * dir; t.pitch += 0.3 // leaning back
            case 3: // chin in hand
                hold(h, head(Vec(x: s * 8 + face * 4, y: -15.5))); hold(1 - h, hip + Vec(x: s * 2, y: 4.5))
                t.lean += 0.07 * s; t.headTilt += 0.09 * s; t.pitch -= 0.15
            default: break
            }
        }
    }

    /// Looks over at whatever a neighbour is up to
    func lookOver(_ t: inout Pose) {
        guard let w = watch, [.idle, .sit].contains(action), talkTo == nil else { return }
        let to = max(-1, min(1, (w.x - x) / 50))
        t.yaw = 0.35 * to; t.gaze = 0.6 * to; t.lookX = to; t.pitch = w.funny ? -0.2 : 0.1
        guard w.funny else { return }
        // Somebody fell over: first startled, then a giggle behind the hand
        watched += 1.0 / 120
        if watched < 0.9 { t.mouth = 0.7; t.eyeOpen = 1 } else {
            t.happy = 1; t.mouth = 0.35; t.crouch += 0.12 * (1 + sin(time * 19)); t.headTilt += 0.05 * sin(time * 5)
            hold(spare, head(Vec(x: face * 7 + side(spare) * 4, y: -12)))
        }
    }

    // MARK: Changing clothes

    func dress(_ dt: Double) {
        let want = Outfit(weather, species)
        if want == outfit { changeIn = .random(in: 0.2...3); dressed = min(1, dressed + dt * 2); return }
        changeIn -= dt // not everybody at once
        if changeIn < 0 { dressed -= dt * 2.4; if dressed <= 0 { dressed = 0; outfit = want } }
    }
    func dressNow() { outfit = Outfit(weather, species); dressed = 1 }
}
