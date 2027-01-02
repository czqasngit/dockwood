import CoreGraphics
import Foundation

/// Draws a character into a small bitmap with vector paths every frame
final class ElfRenderer {
    static let size = CGSize(width: 150, height: 158)   // elf units
    static let origin = Vec(x: 75, y: 28)               // centre of the feet

    let C: Look
    let ctx: CGContext
    let pixel: Double

    init(pixelsPerUnit: Double, species: Species = .elf, size: CGSize = ElfRenderer.size) {
        C = Look(species)
        pixel = pixelsPerUnit
        ctx = CGContext(data: nil, width: Int(size.width * pixel), height: Int(size.height * pixel), bitsPerComponent: 8,
                        bytesPerRow: 0, space: Palette.space,
                        bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
    }

    func render(_ e: Elf) -> CGImage? {
        ctx.clear(CGRect(x: 0, y: 0, width: ctx.width, height: ctx.height))
        ctx.saveGState()
        ctx.scaleBy(x: pixel, y: pixel)
        ctx.translateBy(x: Self.origin.x, y: Self.origin.y)
        if e.pose.slide > 0.01 { // penguin belly slide
            ctx.translateBy(x: 0, y: 12 - 2 * e.pose.slide)
            ctx.rotate(by: -e.pose.yaw * 1.3 * e.pose.slide)
            ctx.translateBy(x: 0, y: -12)
        }
        draw(e)
        ctx.restoreGState()
        return ctx.makeImage()
    }

    // MARK: Helpers

    private func gradient(_ c: [CGColor]) -> CGGradient { Palette.gradient(c) }

    func fill(_ p: CGPath, _ c: [CGColor], from a: Vec, to b: Vec, line: CGColor? = nil, width: Double = 0.8) {
        ctx.saveGState()
        ctx.addPath(p); ctx.clip()
        ctx.drawLinearGradient(gradient(c), start: a.cg, end: b.cg, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        ctx.restoreGState()
        if let line { stroke(p, line, width) }
    }

    func stroke(_ p: CGPath, _ c: CGColor, _ w: Double) {
        ctx.addPath(p); ctx.setStrokeColor(c); ctx.setLineWidth(w); ctx.strokePath()
    }

    func dot(_ c: Vec, _ rx: Double, _ ry: Double, _ color: CGColor) {
        ctx.setFillColor(color)
        ctx.fillEllipse(in: CGRect(x: c.x - rx, y: c.y - ry, width: rx * 2, height: ry * 2))
    }

    func glow(_ c: Vec, _ r: Double, _ color: CGColor) {
        ctx.drawRadialGradient(gradient([color, color.copy(alpha: 0)!]), startCenter: c.cg, startRadius: 0, endCenter: c.cg, endRadius: r, options: [])
    }

    /// Smooth Catmull-Rom curve
    func curve(_ p: [Vec], into path: CGMutablePath, move: Bool) {
        if move { path.move(to: p[0].cg) } else { path.addLine(to: p[0].cg) }
        for i in 0..<(p.count - 1) {
            let a = p[max(i - 1, 0)], b = p[i], c = p[i + 1], d = p[min(i + 2, p.count - 1)]
            path.addCurve(to: c.cg, control1: (b + (c - a) * (1 / 6)).cg, control2: (c - (d - b) * (1 / 6)).cg)
        }
    }

    /// Tube of varying width along a centre line
    func tube(_ p: [Vec], widths w: [Double]) -> CGMutablePath {
        var l: [Vec] = [], r: [Vec] = []
        for i in p.indices {
            let d = p[min(i + 1, p.count - 1)] - p[max(i - 1, 0)]
            let n = Vec(x: -d.y, y: d.x) * (1 / max(d.length, 0.001))
            l.append(p[i] + n * w[i]); r.append(p[i] - n * w[i])
        }
        let path = CGMutablePath()
        curve(l, into: path, move: true); curve(r.reversed(), into: path, move: false)
        path.closeSubpath()
        return path
    }

    /// Two-bone IK, returns the joint position
    private func joint(_ a: Vec, _ b: Vec, _ len: Double, bend: Double) -> Vec {
        let d = b - a, l = max(d.length, 0.01)
        let h = max(0, len * len - l * l / 4).squareRoot()
        return a + d * 0.5 + Vec(x: -d.y / l, y: d.x / l) * (h * bend)
    }

    private func limb(_ a: Vec, _ j: Vec, _ b: Vec) -> CGPath {
        let p = CGMutablePath()
        p.move(to: a.cg)
        // Push the control point outwards so the curve really passes near the joint
        p.addQuadCurve(to: b.cg, control: (j * 1.6 - (a + b) * 0.3).cg)
        return p
    }

    // MARK: Parts

    private func draw(_ e: Elf) {
        let pose = e.pose, facing = max(-1, min(1, pose.yaw * 1.3)), kind = C.species
        // Draw the far limbs first
        let far = pose.yaw >= 0 ? 1 : 0, near = 1 - far, raised = raisedArms(e), grounded = pose.sit >= 0.5 || pose.down > 0.5
        if pose.umbrella > 0.02 { stem(e) }
        if kind == .fox { foxTail(e); foxEars(e) }
        switch kind {
        case .frost: twinTails(e)
        case .bunny: puffTail(e, 4.8); bunnyEars(e)
        case .bear: puffTail(e, 3.8); bearEars(e)
        case .deer: puffTail(e, 3.6); deerHead(e)
        case .dragon: dragonBack(e); dragonHorns(e)
        default: zodiacTail(e); zodiacEars(e)
        }
        if kind.isElfin { backHair(e) }
        if !raised[far] { arm(e, far, facing) }
        if kind == .snake, !grounded { coils(e) } else if !grounded { leg(e, far, facing); leg(e, near, facing) }
        if pose.scarf > 0.02 { scarfTail(e) }
        if kind == .penguin || kind == .dragon { penguinBody(e) } else { body(e) }
        coat(e)
        if kind == .snake, grounded { coils(e) } else if grounded { leg(e, far, facing); leg(e, near, facing) }
        if pose.scarf > 0.02 { scarfWrap(e) }
        if kind == .deer { bell(e) }
        if !raised[near] { arm(e, near, facing) }
        let elfEars = kind.isElfin
        if elfEars { ear(e, far) }
        headShape(e)
        switch kind {
        case .fox: foxFace(e)
        case .penguin: penguinFace(e)
        case .bunny: bunnyFace(e)
        case .bear: bearFace(e)
        case .deer: deerFace(e)
        case .dragon: dragonFace(e)
        case .elf, .frost, .mushroom, .worker: break
        default: zodiacFace(e)
        }
        face(e)
        if elfEars { fringe(e); ear(e, near) }
        switch kind {
        case .elf: hat(e)
        case .frost: hairPin(e)
        case .penguin: beanie(e)
        case .mushroom: mushroomCap(e)
        case .worker: hardHat(e)
        default: break
        }
        if e.snowed > 0.01 { stuckSnow(e) }
        sunglasses(e); blossom(e); wreath(e)
        if e.action == .blow { prop(e) }
        for i in [far, near] where raised[i] { arm(e, i, facing) }
        lantern(e)
        if e.action == .water { prop(e) }
        if e.holding { heldBall(e) }
        if kind == .worker { shovel(e) }
        if pose.umbrella > 0.02 { leafCanopy(e) }
    }

    /// Arms drawn on top, so that head and body don't hide them (the left one waves when the right is busy)
    private func raisedArms(_ e: Elf) -> [Bool] {
        let p = e.pose
        var up = [p.gripL > 0.3, p.gripR > 0.3]
        if p.throwing > 0.3 { up[e.throwArm] = true }
        else if p.contact > 0.3 || p.hug > 0.3 { up[e.frontArm] = true }
        else if p.wave > 0.3 { up[e.isCarrying ? 0 : 1] = true }
        else if (p.reach > 0.3 || p.brow > 0.3) && p.umbrella < 0.4 { up[1] = true }
        return up
    }

    private func leg(_ e: Elf, _ i: Int, _ facing: Double) {
        let hip = e.hipJoint(i), f = e.foot(i), ankle = f + Vec(x: 0, y: 4)
        let bend = e.pose.down > 0.5 ? facing * 0.6 : e.pose.sit > 0.5 ? (C.species == .penguin ? 0 : e.side(i) * -0.5) : facing
        let l = limb(hip, joint(hip, ankle, 6.9, bend: bend), ankle)
        stroke(l, C.legLine, 6.2); stroke(l, C.leg, 5)

        // Little pointed boots that turn continuously with the body
        ctx.saveGState()
        ctx.translateBy(x: f.x, y: f.y + 2)
        ctx.rotate(by: e.footAngle(i) * (facing >= 0 ? 1 : -1) * abs(facing))
        let toe = facing * 6.4 + e.side(i) * (1 - abs(facing)) * 1.6
        let s: Double = toe >= 0 ? 1 : -1, len = max(abs(toe), 3.4)
        let p = CGMutablePath()
        p.move(to: CGPoint(x: -3.4 * s, y: 5))
        p.addCurve(to: CGPoint(x: -3.7 * s, y: -1.4), control1: CGPoint(x: -4 * s, y: 3), control2: CGPoint(x: -4.6 * s, y: 0))
        p.addQuadCurve(to: CGPoint(x: -2 * s, y: -2.1), control: CGPoint(x: -3.2 * s, y: -2.1))
        p.addLine(to: CGPoint(x: len * 0.6 * s, y: -2.1))
        p.addCurve(to: CGPoint(x: (len + 0.8) * s, y: 1.9), control1: CGPoint(x: len * s, y: -2.1), control2: CGPoint(x: (len + 1.6) * s, y: 0))
        p.addCurve(to: CGPoint(x: 3.3 * s, y: 5), control1: CGPoint(x: len * 0.8 * s, y: 1.6), control2: CGPoint(x: 3.2 * s, y: 2.4))
        p.closeSubpath()
        fill(p, boots(e) ?? C.boot, from: Vec(x: 0, y: 5), to: Vec(x: 0, y: -2), line: C.bootLine, width: 0.7)
        if C.species.isElfin {
        let cuff = CGPath(roundedRect: CGRect(x: -4.1, y: 3.7, width: 8.2, height: 2.9), cornerWidth: 1.4, cornerHeight: 1.4, transform: nil)
        fill(cuff, C.cuff, from: Vec(x: 0, y: 7), to: Vec(x: 0, y: 3), line: C.legLine, width: 0.5)
        }
        ctx.restoreGState()
    }

    /// Outline of the tunic, also used for coats: wider by `extra`, hem at `low`
    func gown(_ e: Elf, extra: Double = 0, low: Double = -2.5, wavy: Bool = true) -> CGPath {
        let sway = -e.pose.lean * 14 + sin(e.phase * 4 * .pi) * e.pose.gait * 0.8
        func t(_ x: Double, _ y: Double) -> Vec { e.torso(Vec(x: x, y: y)) }
        let w = 13.4 - abs(e.pose.yaw) * 1.6 + 1.5 * e.pose.sit + extra
        let p = CGMutablePath()
        p.move(to: t(-6 - extra * 0.3, 21).cg)
        p.addCurve(to: t(-w + sway, low).cg, control1: t(-9.5 - extra, 16).cg, control2: t(-10.5 - extra + sway * 0.4, 6).cg)
        if wavy {
            let n = 5
            for i in 0..<n {
                let a = -w + 2 * w * Double(i) / Double(n), b = -w + 2 * w * Double(i + 1) / Double(n)
                p.addQuadCurve(to: t(b + sway, low).cg, control: t((a + b) / 2 + sway, low - 2.9).cg)
            }
        } else { p.addQuadCurve(to: t(w + sway, low).cg, control: t(sway, low - 3.4).cg) }
        p.addCurve(to: t(6 + extra * 0.3, 21).cg, control1: t(10.5 + extra + sway * 0.4, 6).cg, control2: t(9.5 + extra, 16).cg)
        p.closeSubpath()
        return p
    }

    private func body(_ e: Elf) {
        let sway = -e.pose.lean * 14 + sin(e.phase * 4 * .pi) * e.pose.gait * 0.8
        func t(_ x: Double, _ y: Double) -> Vec { e.torso(Vec(x: x, y: y)) }
        let w = 13.4 - abs(e.pose.yaw) * 1.6 + 1.5 * e.pose.sit, p = gown(e)
        fill(p, C.tunic, from: t(-4, 20), to: t(6, -5), line: C.hatLine)
        ctx.saveGState()
        ctx.addPath(p); ctx.clip()
        glow(t(-5, 13), 11, C.tunicShine)
        if C.species == .frost { // fur-trimmed hem
            let f = CGMutablePath()
            f.move(to: t(-w + sway, -2).cg); f.addQuadCurve(to: t(w + sway, -2).cg, control: t(sway, -4.6).cg)
            stroke(f, rgb(0xFFFFFF), 4.6)
        }
        if C.species == .worker { // reflective stripes
            for y in [11.5, 3.0] {
                let f = CGMutablePath()
                f.move(to: t(-16, y).cg); f.addQuadCurve(to: t(16, y).cg, control: t(0, y - 2.2).cg)
                stroke(f, rgb(0xFFF7B8), 3.4); stroke(f, rgb(0xE9F0F5), 1.7)
            }
        }
        // Belt
        let belt = CGMutablePath()
        belt.move(to: t(-16, 6.2).cg); belt.addQuadCurve(to: t(16, 6.2).cg, control: t(0, 4).cg)
        if C.species == .elf { stroke(belt, rgb(0x7A4A30), 2.6); stroke(belt, rgb(0xA66C46), 1.3) }
        ctx.restoreGState()
        guard C.species == .elf else { // buttons
            for y in [12.5, 6.5] {
                let b = t(e.pose.yaw * 6, y)
                dot(b, 1.6, 1.6, C.hatLine); dot(b, 1.25, 1.25, rgb(0xFFFFFF))
            }
            return
        }
        let b = t(e.pose.yaw * 6, 5.2)
        dot(b, 2.2, 2, rgb(0xE8B23F)); dot(b + Vec(x: -0.5, y: 0.5), 0.9, 0.8, rgb(0xFFF1BC))
    }

    private func arm(_ e: Elf, _ i: Int, _ facing: Double) {
        if C.species == .penguin { return flipper(e, i) }
        let s = e.shoulder(i), h = e.hand(i)
        let raised = h.y > s.y - 4, gripping = (i == 0 ? e.pose.gripL : e.pose.gripR) > 0.4
        // Elbows point outwards when a hand rests on something
        // and a hand at the forehead goes around the big head, not across the face
        let far = (h - s).length, around = gripping && h.y > s.y + 14
        let elbow = around ? joint(s, h, far * 0.68, bend: -e.side(i)) : joint(s, h, 7, bend: raised ? -e.side(i) : gripping ? e.side(i) * 0.9 : (abs(facing) > 0.4 ? -facing : e.side(i) * -0.5))
        let l = limb(s, elbow, h), worn = sleeve(e)
        if let worn, worn.short {
            stroke(l, C.handLine, 5.6); stroke(l, C.hand, 4.5)
            let top = CGMutablePath()
            top.move(to: s.cg); top.addLine(to: mix(s, elbow, 0.75).cg)
            stroke(top, worn.line, 7.4); stroke(top, worn.fill, 6.2)
        } else {
            stroke(l, worn?.line ?? C.sleeveLine, 6.6)
            stroke(l, worn?.fill ?? C.sleeve, 5.4)
        }
        let d = h - s, u = d * (1 / max(d.length, 0.01))
        let hand = h + u * 1.8
        if mitten(e) { dot(hand, 3.9, 3.9, C.scarfLine); dot(hand, 3.4, 3.4, C.scarfMain); glow(hand + Vec(x: -1, y: 1), 2, C.scarfShine) }
        else { dot(hand, 3.1, 3.1, C.handLine); dot(hand, 2.6, 2.6, C.hand) }
        if C.species == .dragon || worn?.short == true { return } // no sleeves
        let c = CGMutablePath()
        let n = Vec(x: -u.y, y: u.x)
        c.move(to: (h + n * 2.3).cg); c.addLine(to: (h - n * 2.3).cg)
        stroke(c, rgb(0xFFF6E4), 2.2)
    }

    func headPath(_ e: Elf) -> CGPath {
        let y = e.face
        func h(_ x: Double, _ yy: Double) -> CGPoint { e.head(Vec(x: x, y: yy)).cg }
        let p = CGMutablePath() // round face with slightly puffed cheeks, fuller on the facing side
        p.move(to: h(0, 18.5))
        p.addCurve(to: h(20 + y * 0.8, -1), control1: h(12, 18.5), control2: h(20.5, 9))
        p.addCurve(to: h(y * 3, -16.2), control1: h(19.5 + y * 1.4, -10.5), control2: h(10 + y * 3, -16.2))
        p.addCurve(to: h(-20 + y * 0.8, -1), control1: h(-10 + y * 3, -16.2), control2: h(-19.5 + y * 1.4, -10.5))
        p.addCurve(to: h(0, 18.5), control1: h(-20.5, 9), control2: h(-12, 18.5))
        return p
    }

    private func headShape(_ e: Elf) {
        fill(headPath(e), C.skin, from: e.head(Vec(x: -3, y: 6)), to: e.head(Vec(x: 5, y: -17)), line: C.skinLine)
    }

    private func backHair(_ e: Elf) {
        let y = e.face
        func h(_ x: Double, _ yy: Double) -> CGPoint { e.head(Vec(x: x - y * 3.5, y: yy)).cg }
        let p = CGMutablePath()
        p.move(to: h(0, 17))
        p.addCurve(to: h(20.5, -11), control1: h(18, 17), control2: h(23.5, 2))
        p.addQuadCurve(to: h(13, -14.5), control: h(19, -16))
        p.addQuadCurve(to: h(0, -17), control: h(8, -18.5))
        p.addQuadCurve(to: h(-13, -14.5), control: h(-8, -18.5))
        p.addQuadCurve(to: h(-20.5, -11), control: h(-19, -16))
        p.addCurve(to: h(0, 17), control1: h(-23.5, 2), control2: h(-18, 17))
        fill(p, [C.hair[0], C.hairLow], from: e.head(Vec(x: 0, y: 8)), to: e.head(Vec(x: 0, y: -18)), line: C.hairLine)
    }

    private func ear(_ e: Elf, _ i: Int) {
        let s = e.side(i), th = e.faceTheta
        let bx = s * 19.2 * cos(th)
        let twitch = max(0, sin(e.time * 0.8 + Double(i)) - 0.96) * sin(e.time * 34) * 28
        func h(_ x: Double, _ y: Double) -> Vec { e.head(Vec(x: bx + s * x, y: y)) }
        let l = 11.5 * (1 - abs(e.face) * 0.12)
        let p = CGMutablePath()
        p.move(to: h(-2.5, 3).cg)
        p.addCurve(to: h(l, 6.5 + twitch).cg, control1: h(2, 5.6).cg, control2: h(l * 0.6, 5.4).cg)
        p.addCurve(to: h(-2, -6).cg, control1: h(l * 0.8, 0).cg, control2: h(3.5, -6).cg)
        p.addQuadCurve(to: h(-2.5, 3).cg, control: h(-4, -1.5).cg)
        fill(p, C.skin, from: h(2, 5), to: h(0, -7), line: C.skinLine)
        let q = CGMutablePath()
        q.move(to: h(0, 1.4).cg)
        q.addQuadCurve(to: h(l * 0.7, 4.4 + twitch * 0.7).cg, control: h(4, 3.4).cg)
        q.addQuadCurve(to: h(0, -3.2).cg, control: h(4.4, -1).cg)
        q.closeSubpath()
        ctx.addPath(q); ctx.setFillColor(rgb(0xF0A08A, 0.6)); ctx.fillPath()
    }

    /// Features sit on a sphere: they shift as the head turns, and the far side narrows
    func onFace(_ e: Elf, _ a: Double, _ v: Double) -> Vec { e.head(Vec(x: 19 * sin(a + e.faceTheta * 0.62), y: v + e.pose.pitch * 1.3)) }

    private func face(_ e: Elf) {
        let p = e.pose, y = e.face
        func on(_ a: Double, _ v: Double) -> Vec { onFace(e, a, v) }
        ctx.saveGState()
        ctx.addPath(headPath(e)); ctx.clip()
        for s in [-1.0, 1.0] { glow(on(s * 0.68, -8), 5.2, C.blush) }
        ctx.restoreGState()

        for s in [-1.0, 1.0] {
            let c = on(s * 0.4, -3.2)
            let narrow = max(0.62, cos(s * 0.4 + e.faceTheta * 0.62) + 0.06)
            let rx = 3.5 * narrow, open = p.eyeOpen * (1 - p.happy), ry = 4.9 * open
            if open < 0.28 {
                let up = p.happy > 0.5 ? 2.6 : -1.7 // smiling eyes curve up, closed eyes curve down
                let a = CGMutablePath()
                a.move(to: (c + Vec(x: -rx, y: -0.6)).cg)
                a.addQuadCurve(to: (c + Vec(x: rx, y: -0.6)).cg, control: (c + Vec(x: 0, y: -0.6 + up * 1.6)).cg)
                stroke(a, rgb(0x4A2B22), 1.5)
            } else {
                let r = CGRect(x: c.x - rx, y: c.y - ry, width: rx * 2, height: ry * 2)
                ctx.saveGState()
                ctx.addEllipse(in: r); ctx.clip()
                ctx.drawLinearGradient(gradient([rgb(0x2B1A22), rgb(0x3E2A33), C.iris]), start: CGPoint(x: c.x, y: c.y + ry),
                                       end: CGPoint(x: c.x, y: c.y - ry), options: [])
                glow(c + Vec(x: p.lookX * 1.2, y: -ry * 0.75), 3, C.irisGlow)
                let g = Vec(x: p.lookX * 0.9, y: p.pitch * 0.5)
                dot(c + g + Vec(x: -1 * narrow, y: ry * 0.4), 1.4 * narrow, 1.55 * open, rgb(0xFFFFFF))
                dot(c + g + Vec(x: 1.2 * narrow, y: -ry * 0.3), 0.65, 0.65 * open, rgb(0xFFFFFF, 0.85))
                ctx.restoreGState()
                let lid = CGMutablePath() // upper lashes
                lid.move(to: (c + Vec(x: -rx - (s < 0 ? 0.9 : 0), y: ry * 0.4)).cg)
                lid.addQuadCurve(to: (c + Vec(x: rx + (s > 0 ? 0.9 : 0), y: ry * 0.4)).cg, control: (c + Vec(x: 0, y: ry * 1.55)).cg)
                stroke(lid, rgb(0x3A2019), 1.1)
            }
            let b = CGMutablePath()
            let bc = on(s * 0.4, 4 + p.happy * 0.8 + p.mouth * 0.5)
            b.move(to: (bc + Vec(x: -2.4 * narrow, y: s < 0 ? -0.5 - p.sad : 0.1 + p.sad * 1.7)).cg)
            b.addQuadCurve(to: (bc + Vec(x: 2.4 * narrow, y: s > 0 ? -0.5 - p.sad : 0.1 + p.sad * 1.7)).cg, control: (bc + Vec(x: 0, y: 1.2)).cg)
            stroke(b, C.brow, 0.9)
        }

        if C.species == .penguin || C.species == .rooster { return beak(e) }
        let nose = on(0.02, -6.6) + Vec(x: y * 0.8, y: 0)
        if C.species == .deer {
            glow(nose, 6.5, rgb(0xFF5A4A, 0.4))
            dot(nose, 2.9, 2.5, rgb(0xB51F2C)); dot(nose, 2.5, 2.1, rgb(0xEE4242)); dot(nose + Vec(x: -0.8, y: 0.8), 0.8, 0.6, rgb(0xFFFFFF, 0.85))
        } else if C.species == .bear {
            dot(nose, 2.9, 2, rgb(0x3A2114)); dot(nose + Vec(x: -0.8, y: 0.7), 0.8, 0.5, rgb(0xFFFFFF, 0.65))
        } else if C.species == .bunny {
            dot(nose, 1.6, 1.2, rgb(0xF07F98))
        } else if C.species == .dragon {
            for s in [-1.0, 1.0] { dot(nose + Vec(x: s * 2, y: 0.4), 0.7, 0.6, rgb(0x12594F, 0.7)) }
        } else if C.species == .fox {
            dot(nose, 2.1, 1.5, rgb(0x3C211A)); dot(nose + Vec(x: -0.5, y: 0.5), 0.6, 0.4, rgb(0xFFFFFF, 0.7))
        } else if !zodiacNose(e, nose) { dot(nose, 0.95, 0.7, rgb(0xEE9A80, 0.85)) }
        let m = on(0, C.species == .pig ? -11.8 : -9.6), mw = 2.5 * max(0.7, cos(e.faceTheta * 0.62))
        let q = CGMutablePath()
        q.move(to: (m + Vec(x: -mw, y: 0.4)).cg)
        if p.mouth > 0.15 {
            q.addQuadCurve(to: (m + Vec(x: mw, y: 0.4)).cg, control: (m + Vec(x: 0, y: -0.4)).cg)
            q.addQuadCurve(to: (m + Vec(x: -mw, y: 0.4)).cg, control: (m + Vec(x: 0, y: -1 - 5.4 * p.mouth)).cg)
            fill(q, [rgb(0x9A3B40), rgb(0xF08A85)], from: m, to: m + Vec(x: 0, y: -3), line: rgb(0x7C2F33, 0.7), width: 0.5)
        } else {
            q.addQuadCurve(to: (m + Vec(x: mw, y: 0.4)).cg, control: (m + Vec(x: 0, y: -1.9 + p.sad * 5)).cg)
            stroke(q, rgb(0x9C4A3E), 1)
        }
    }

    private func fringe(_ e: Elf) {
        let y = e.face
        func h(_ x: Double, _ yy: Double) -> CGPoint { e.head(Vec(x: x, y: yy)).cg }
        let o = y * 5
        let p = CGMutablePath()
        p.move(to: h(-20.3, 9))
        p.addCurve(to: h(-18.6 + o * 0.25, -7), control1: h(-21.6, 3), control2: h(-20.6, -3))
        p.addQuadCurve(to: h(-13 + o * 0.7, 3.4), control: h(-15 + o * 0.5, -1.5))
        p.addQuadCurve(to: h(-6.5 + o, 1.6), control: h(-9.5 + o, 1.2))
        p.addQuadCurve(to: h(-1 + o, 5), control: h(-3 + o, 2.6))
        p.addQuadCurve(to: h(6 + o, 1.8), control: h(2 + o, 2))
        p.addQuadCurve(to: h(13 + o * 0.7, 3.8), control: h(10 + o, 1.6))
        p.addQuadCurve(to: h(18.6 + o * 0.25, -7), control: h(15 + o * 0.5, -1.5))
        p.addCurve(to: h(20.3, 9), control1: h(20.6, -3), control2: h(21.6, 3))
        if C.species == .frost { // no hat, so hair covers the crown
            p.addCurve(to: h(-20.3, 9), control1: h(18, 27), control2: h(-18, 27))
        } else { p.addQuadCurve(to: h(-20.3, 9), control: h(0, 17)) }
        fill(p, C.hair, from: e.head(Vec(x: -4, y: 9)), to: e.head(Vec(x: 3, y: -5)), line: C.hairLine, width: 0.7)
        for x in [-9.0, 3, 10] {
            let s = CGMutablePath()
            s.move(to: h(x + o * 0.6, 8)); s.addQuadCurve(to: h(x + o * 0.9 + 1.5, 3.6), control: h(x + o * 0.7 - 0.6, 5.5))
            stroke(s, C.hairShine, 0.8)
        }
    }

    private func hat(_ e: Elf) {
        let w = Vec(x: e.x, y: e.height)
        let c = e.hat.p.map { $0 - w }
        func h(_ x: Double, _ y: Double) -> Vec { e.head(Vec(x: x, y: y)) }
        // Hat body: brim → dome → spring-chain tip, one continuous outline
        var l: [Vec] = [h(-21, 6.5), h(-18.6, 13.5)], r: [Vec] = [h(21, 6.5), h(18.6, 13.5)]
        let widths = [11.5, 7.4, 4.2, 1.6]
        for i in c.indices {
            let d = c[min(i + 1, 3)] - c[max(i - 1, 0)]
            var n = Vec(x: -d.y, y: d.x) * (1 / max(d.length, 0.01))
            if i == 0 { n = h(-1, 0) - h(0, 0) }
            let base = i == 0 ? c[0] + (h(0, 4.5) - h(0, 0)) : c[i]
            l.append(base + n * widths[i]); r.append(base - n * widths[i])
        }
        let p = CGMutablePath()
        curve(l, into: p, move: true)
        curve(r.reversed(), into: p, move: false)
        p.addQuadCurve(to: l[0].cg, control: h(0, 13).cg)
        p.closeSubpath()
        fill(p, C.hat, from: h(-9, 22), to: h(12, 5), line: C.hatLine)
        ctx.saveGState()
        ctx.addPath(p); ctx.clip()
        glow(h(-8 + e.face * 3, 18), 11, rgb(0xF0FFE0, 0.42))
        for k in [0.35, 0.7] { // fabric folds
            let a = mix(c[0], c[1], k), f = CGMutablePath()
            f.move(to: (a + Vec(x: -7, y: 1)).cg); f.addQuadCurve(to: (a + Vec(x: 4, y: 0)).cg, control: (a + Vec(x: -1, y: -2.4)).cg)
            stroke(f, rgb(0x1F6B5A, 0.25), 0.9)
        }
        ctx.restoreGState()

        // Furry brim
        let brim = CGMutablePath()
        brim.move(to: h(-20.6, 6.6).cg); brim.addQuadCurve(to: h(20.6, 6.6).cg, control: h(e.face * 2, 13).cg)
        stroke(brim, rgb(0xB9A27F, 0.75), 6); stroke(brim, rgb(0xFFF8EA), 4.9)
        ctx.saveGState(); ctx.translateBy(x: 0, y: -0.9); stroke(brim, rgb(0xE6D8BD, 0.55), 1.6); ctx.restoreGState()

        // Glowing bobble at the tip
        let tip = c[3], pulse = 0.75 + 0.25 * sin(e.time * 2.4)
        ctx.saveGState(); ctx.setAlpha(pulse); glow(tip, 11, rgb(0xFFE58A, 0.5)); ctx.restoreGState()
        dot(tip, 3.4, 3.4, rgb(0xF0B93C)); dot(tip, 2.9, 2.9, rgb(0xFFE07A)); dot(tip + Vec(x: -0.9, y: 1), 1.1, 1, rgb(0xFFFDEB))
    }

    private func scarfWrap(_ e: Elf) {
        func t(_ x: Double, _ y: Double) -> CGPoint { e.torso(Vec(x: x, y: y)).cg }
        let p = CGMutablePath()
        p.move(to: t(-9, 20.5)); p.addQuadCurve(to: t(9, 20.5), control: t(e.pose.yaw * 2, 15.5))
        ctx.saveGState()
        ctx.setAlpha(e.pose.scarf)
        stroke(p, C.scarfLine, 7); stroke(p, C.scarfMain, 5.8)
        ctx.saveGState(); ctx.translateBy(x: 0, y: 1.2); stroke(p, C.scarfShine, 1.5); ctx.restoreGState()
        ctx.restoreGState()
    }

    private func scarfTail(_ e: Elf) {
        let w = Vec(x: e.x, y: e.height), c = e.scarfTail.p.map { $0 - w }
        ctx.saveGState()
        ctx.setAlpha(e.pose.scarf)
        fill(tube(c, widths: [2.4, 2.9, 3.2, 3.4]), C.scarf, from: c[0], to: c[3], line: C.scarfLine, width: 0.7)
        let d = c[3] - c[2], n = Vec(x: -d.y, y: d.x) * (1 / max(d.length, 0.01)), u = d * (1 / max(d.length, 0.01))
        for k in [-2.4, -0.8, 0.8, 2.4] { // tassels
            let f = CGMutablePath()
            f.move(to: (c[3] + n * k).cg); f.addLine(to: (c[3] + n * k * 1.15 + u * 2.6).cg)
            stroke(f, rgb(0xFFD9C9), 0.9)
        }
        ctx.restoreGState()
    }

    private func stem(_ e: Elf) {
        let h = e.hand(1), c = e.canopy, d = c - h, u = d * (1 / max(d.length, 0.01))
        let p = CGMutablePath()
        p.move(to: (h - u * 5).cg)
        p.addQuadCurve(to: (c + Vec(x: 0, y: 2)).cg, control: (mix(h, c, 0.5) + Vec(x: 5, y: 0)).cg)
        ctx.saveGState(); ctx.setAlpha(e.pose.umbrella)
        stroke(p, rgb(0x3C7A40), 2.8); stroke(p, rgb(0x8CC663), 1.5)
        ctx.restoreGState()
    }

    /// Lotus-leaf umbrella
    private func leafCanopy(_ e: Elf) {
        let c = e.canopy, k = 0.3 + 0.7 * e.pose.umbrella
        ctx.saveGState()
        ctx.setAlpha(e.pose.umbrella)
        ctx.translateBy(x: c.x, y: c.y)
        ctx.rotate(by: -e.pose.lean * 0.7 + sin(e.time * 1.3) * 0.03)
        ctx.scaleBy(x: k, y: k)
        let j = sin(e.time * 7) * 0.35
        let p = CGMutablePath()
        p.move(to: CGPoint(x: -32, y: -6 + j))
        p.addCurve(to: CGPoint(x: 0, y: 11), control1: CGPoint(x: -29, y: 5), control2: CGPoint(x: -14, y: 11))
        p.addCurve(to: CGPoint(x: 32, y: -6 - j), control1: CGPoint(x: 14, y: 11), control2: CGPoint(x: 29, y: 5))
        p.addQuadCurve(to: CGPoint(x: 20, y: -5.5), control: CGPoint(x: 27, y: -9))
        p.addQuadCurve(to: CGPoint(x: 7, y: -4.6), control: CGPoint(x: 13, y: -2.2))
        p.addQuadCurve(to: CGPoint(x: -7, y: -4.6), control: CGPoint(x: 0, y: -7.6))
        p.addQuadCurve(to: CGPoint(x: -20, y: -5.5), control: CGPoint(x: -13, y: -2.2))
        p.addQuadCurve(to: CGPoint(x: -32, y: -6 + j), control: CGPoint(x: -27, y: -9))
        fill(p, C.leaf, from: Vec(x: -8, y: 11), to: Vec(x: 10, y: -8), line: C.leafLine)
        ctx.addPath(p); ctx.clip()
        glow(Vec(x: -11, y: 6), 13, rgb(0xF8FFD8, 0.5))
        for x in [-27.0, -15, 0, 15, 27] { // leaf veins
            let v = CGMutablePath()
            v.move(to: CGPoint(x: 0, y: 10)); v.addQuadCurve(to: CGPoint(x: x, y: -6), control: CGPoint(x: x * 0.75, y: 6))
            stroke(v, rgb(0xE6F7B0, 0.6), 0.8)
        }
        ctx.restoreGState()
    }
}
