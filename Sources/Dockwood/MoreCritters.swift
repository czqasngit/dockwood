import CoreGraphics
import Foundation

/// Parts specific to the bunny, bear, reindeer, mushroom sprite and dragon
extension ElfRenderer {
    /// Little round tail that peeks out when the character turns
    func puffTail(_ e: Elf, _ r: Double) {
        let c = e.hip + Vec(x: -e.pose.yaw * 13, y: 2)
        dot(c, r + 0.7, r + 0.7, C.skinLine); dot(c, r, r, C.skin[0]); glow(c + Vec(x: 1, y: -1.5), r, C.skin[1])
    }

    private func twitch(_ e: Elf, _ i: Int) -> Double { max(0, sin(e.time * 0.9 + Double(i) * 1.7) - 0.95) * sin(e.time * 30) * 26 }

    private func onHead(_ e: Elf, _ paint: () -> Void) {
        ctx.saveGState()
        ctx.addPath(headPath(e)); ctx.clip()
        paint()
        ctx.restoreGState()
    }

    // MARK: Bunny

    func bunnyEars(_ e: Elf) {
        let w = Vec(x: e.x, y: e.height)
        for i in e.pose.yaw >= 0 ? [1, 0] : [0, 1] {
            let c = e.tails[i].p.map { $0 - w }
            fill(tube(c, widths: [4.4, 5.9, 5.6, 2.2]), C.skin, from: c[3], to: c[0], line: C.skinLine)
            dot(c[3], 2.1, 2.1, C.skin[0])
            fill(tube([mix(c[0], c[1], 0.4), c[1], c[2], mix(c[2], c[3], 0.6)], widths: [1.8, 3.1, 3, 0.8]), [rgb(0xFFC4CE), rgb(0xF59DAF)], from: c[2], to: c[0])
        }
    }

    func bunnyFace(_ e: Elf) {
        onHead(e) {
            for s in [-1.0, 1.0] { dot(onFace(e, s * 0.14, -10), 4.6, 3.9, rgb(0xFFFFFF)) }
        }
        let p = CGMutablePath(), y = e.face * 4 // fluffy forelock
        func h(_ x: Double, _ v: Double) -> CGPoint { e.head(Vec(x: x + y, y: v)).cg }
        p.move(to: h(-6, 17.5)); p.addQuadCurve(to: h(-4, 10), control: h(-7.5, 12.5)); p.addQuadCurve(to: h(0, 11.6), control: h(-2, 9.4))
        p.addQuadCurve(to: h(4.4, 10.4), control: h(2, 9)); p.addQuadCurve(to: h(6, 17.5), control: h(7.6, 13)); p.addQuadCurve(to: h(-6, 17.5), control: h(0, 23))
        fill(p, [rgb(0xFFFFFF), rgb(0xE9E6F2)], from: e.head(Vec(x: 0, y: 19)), to: e.head(Vec(x: 0, y: 9)), line: C.skinLine, width: 0.6)
    }

    // MARK: Bear

    func bearEars(_ e: Elf) {
        for i in 0...1 {
            let c = e.head(Vec(x: e.side(i) * 14 * cos(e.faceTheta) - e.face * 2, y: 14.5 + twitch(e, i) * 0.15))
            dot(c, 7.2, 7, C.skinLine); dot(c, 6.5, 6.3, C.skin[0])
            dot(c + Vec(x: 0, y: -0.6), 3.9, 3.7, rgb(0xEFC08F))
        }
    }

    func bearFace(_ e: Elf) {
        onHead(e) { dot(onFace(e, 0, -9.4), 8.6, 6.5, rgb(0xF8DDB8)) }
    }

    // MARK: Reindeer

    func deerHead(_ e: Elf) {
        for i in 0...1 {
            let s = e.side(i), x = s * 7.5 * cos(e.faceTheta) - e.face * 2
            func a(_ dx: Double, _ y: Double) -> CGPoint { e.head(Vec(x: x + s * dx, y: y)).cg }
            let antler = CGMutablePath()
            antler.move(to: a(0, 14)); antler.addCurve(to: a(7, 35), control1: a(1, 22), control2: a(9, 26))
            antler.move(to: a(2.6, 22.5)); antler.addQuadCurve(to: a(-2.4, 30), control: a(-1.6, 25))
            antler.move(to: a(6.6, 27)); antler.addQuadCurve(to: a(13, 31.5), control: a(11.5, 27))
            stroke(antler, rgb(0x5E3A22, 0.75), 4.3); stroke(antler, rgb(0xA8754A), 3.1); stroke(antler, rgb(0xD3A271, 0.8), 1.1)

            let bx = s * 17 * cos(e.faceTheta), tw = twitch(e, i)
            func h(_ dx: Double, _ y: Double) -> Vec { e.head(Vec(x: bx + s * dx, y: y)) }
            func ear(_ k: Double) -> CGPath {
                let p = CGMutablePath()
                p.move(to: h(-2, 10.5).cg)
                p.addCurve(to: h(13.5 * k, 8 + tw * 0.4).cg, control1: h(3, 15.5 * k + 2 * (1 - k)).cg, control2: h(9 * k, 14).cg)
                p.addCurve(to: h(-2, 4).cg, control1: h(10 * k, 3.5).cg, control2: h(3, 2.5 + 2 * (1 - k)).cg)
                p.closeSubpath()
                return p
            }
            fill(ear(1), C.skin, from: h(4, 14), to: h(4, 3), line: C.skinLine)
            fill(ear(0.68), [rgb(0xFFE9D6), rgb(0xF2B8A0)], from: h(4, 12), to: h(4, 4))
        }
    }

    func deerFace(_ e: Elf) {
        onHead(e) {
            dot(onFace(e, 0, -10.4), 9.4, 6.8, rgb(0xFFF1DF))
            for (a, y, r) in [(-0.22, 11.5, 1.5), (0.05, 13.6, 1.7), (0.3, 11.2, 1.4), (0.78, 0.5, 1.2), (-0.78, 0.5, 1.2)] { dot(onFace(e, a, y), r, r * 0.85, rgb(0xFFF1DF, 0.9)) }
        }
    }

    func bell(_ e: Elf) {
        let c = e.torso(Vec(x: e.pose.yaw * 6, y: 13.2)) + Vec(x: sin(e.phase * 4 * .pi) * e.pose.gait, y: 0)
        dot(c, 3.3, 3.2, rgb(0x9A6A14, 0.8)); dot(c, 2.8, 2.7, rgb(0xF4C64E)); dot(c + Vec(x: -0.9, y: 0.9), 0.9, 0.8, rgb(0xFFF6CF)); dot(c + Vec(x: 0, y: -1.5), 0.8, 0.7, rgb(0x7A4E10))
    }

    // MARK: Mushroom sprite

    func mushroomCap(_ e: Elf) {
        func h(_ x: Double, _ y: Double) -> Vec { e.head(Vec(x: x, y: y)) }
        // The top wobbles softly with the same spring as the other hats
        let lag = (e.hat.p[1] - Vec(x: e.x, y: e.height) - h(0, 23)) * 0.4, yaw = e.face
        let gills = CGMutablePath()
        gills.move(to: h(-27, 8.5).cg); gills.addQuadCurve(to: h(27, 8.5).cg, control: h(yaw * 2, 2.5).cg); gills.addQuadCurve(to: h(-27, 8.5).cg, control: h(yaw * 2, 19).cg)
        fill(gills, [rgb(0xFFF4DF), rgb(0xE3C9A6)], from: h(0, 12), to: h(0, 5), line: rgb(0xA98256, 0.55), width: 0.7)
        for x in stride(from: -21.0, through: 21, by: 6) {
            let g = CGMutablePath()
            g.move(to: h(x, 7 + abs(x) * 0.06).cg); g.addLine(to: h(x * 0.8, 12).cg)
            stroke(g, rgb(0xC9A67C, 0.55), 0.7)
        }
        let p = CGMutablePath()
        p.move(to: h(-28, 9.5).cg)
        p.addCurve(to: (h(0, 38) + lag).cg, control1: h(-28.5, 22).cg, control2: (h(-15, 38) + lag).cg)
        p.addCurve(to: h(28, 9.5).cg, control1: (h(15, 38) + lag).cg, control2: h(28.5, 22).cg)
        p.addQuadCurve(to: h(24, 8).cg, control: h(27.6, 6.8).cg)
        p.addQuadCurve(to: h(-24, 8).cg, control: h(yaw * 2, 15).cg)
        p.addQuadCurve(to: h(-28, 9.5).cg, control: h(-27.6, 6.8).cg)
        fill(p, C.hat, from: h(-8, 34), to: h(9, 8), line: C.hatLine)
        ctx.saveGState()
        ctx.addPath(p); ctx.clip()
        for (a, y, r) in [(-0.95, 15.0, 4.0), (-0.3, 21.5, 5.4), (0.42, 15.8, 3.6), (0.55, 27.5, 3.6), (1.15, 19.5, 4.2), (-0.62, 31.0, 2.9), (0.02, 33.8, 2.4)] {
            let t = a + yaw * 0.55, c = h(25 * sin(t) * (1 - max(0, y - 18) * 0.022), y) + lag * (y / 38)
            let rx = r * max(0.35, cos(t))
            dot(c + Vec(x: 0.4, y: -0.6), rx, r * 0.86, rgb(0x9E2233, 0.35)); dot(c, rx, r * 0.84, rgb(0xFFF8EC))
        }
        glow(h(-10, 27) + lag, 13, rgb(0xFFFFFF, 0.3))
        ctx.restoreGState()
    }

    // MARK: Dragon

    func dragonBack(_ e: Elf) {
        let w = Vec(x: e.x, y: e.height), c = e.tails[0].p.map { $0 - w }
        let d = c[3] - c[2], u = d * (1 / max(d.length, 0.01)), n = Vec(x: -u.y, y: u.x)
        let tip = CGMutablePath()
        tip.move(to: (c[3] + u * 8).cg)
        tip.addQuadCurve(to: (c[3] + n * 5.4 - u * 1).cg, control: (c[3] + n * 3.6 + u * 4).cg)
        tip.addQuadCurve(to: (c[3] - n * 5.4 - u * 1).cg, control: (c[3] + u * 1.6).cg)
        tip.addQuadCurve(to: (c[3] + u * 8).cg, control: (c[3] - n * 3.6 + u * 4).cg)
        fill(tube(c, widths: [5.4, 4, 2.7, 1.5]), C.skin, from: c[1] + Vec(x: 0, y: 5), to: c[1] - Vec(x: 0, y: 5), line: C.skinLine)
        fill(tip, C.wing, from: c[3] + u * 8, to: c[3], line: C.wingLine)

        for i in 0...1 {
            let s = e.side(i), k = max(0.42, cos(e.theta)), f = e.wingBeat
            let root = e.torso(Vec(x: s * 5 * k - e.pose.yaw * 6, y: 14))
            func q(_ x: Double, _ y: Double) -> CGPoint { // rotated by the wing beat
                let a = f * 0.75, xx = x * cos(a) - y * sin(a), yy = x * sin(a) + y * cos(a)
                return (root + Vec(x: s * xx * k - e.pose.yaw * 3, y: yy)).cg
            }
            let p = CGMutablePath()
            p.move(to: q(0, 0))
            p.addQuadCurve(to: q(27, 19), control: q(9, 18))
            p.addQuadCurve(to: q(23, 7), control: q(22, 13)); p.addQuadCurve(to: q(14.5, 1.5), control: q(17, 6)); p.addQuadCurve(to: q(5, -5), control: q(9.5, 0.5))
            p.closeSubpath()
            fill(p, C.wing, from: root + Vec(x: 0, y: 18), to: root - Vec(x: 0, y: 6), line: C.wingLine)
            let bones = CGMutablePath()
            for t in [(23.0, 7.0), (14.5, 1.5)] { bones.move(to: q(6, 8)); bones.addLine(to: q(t.0, t.1)) }
            stroke(bones, C.wingLine, 0.8)
        }
    }

    func dragonHorns(_ e: Elf) {
        func h(_ x: Double, _ y: Double) -> Vec { e.head(Vec(x: x - e.face * 3, y: y)) }
        for (x, y, r) in [(-e.face * 9, 16.0, 4.0), (-e.face * 3, 18, 4.8)] { // crest
            let p = CGMutablePath()
            p.move(to: h(x - r, y - 1).cg); p.addQuadCurve(to: h(x - e.face * 3, y + r * 1.7).cg, control: h(x - r * 0.6, y + r).cg); p.addQuadCurve(to: h(x + r, y - 1).cg, control: h(x + r * 0.6, y + r).cg)
            p.closeSubpath()
            fill(p, C.wing, from: h(x, y + 7), to: h(x, y), line: C.wingLine)
        }
        for i in 0...1 {
            let s = e.side(i), x = s * 11.5 * cos(e.faceTheta)
            func a(_ dx: Double, _ y: Double) -> Vec { h(x + s * dx, y) }
            let p = CGMutablePath()
            p.move(to: a(-4, 13).cg); p.addQuadCurve(to: a(5.5, 27).cg, control: a(-2.5, 22).cg); p.addQuadCurve(to: a(4.4, 10).cg, control: a(5.4, 18).cg)
            p.closeSubpath()
            fill(p, [rgb(0xFFF6DD), rgb(0xE6C48C)], from: a(3, 26), to: a(0, 12), line: rgb(0x8E6A35, 0.6))
            let ear = CGMutablePath(), b = s * 18 * cos(e.faceTheta), tw = twitch(e, i) // small fins instead of ears
            func f(_ dx: Double, _ y: Double) -> CGPoint { e.head(Vec(x: b + s * dx, y: y)).cg }
            ear.move(to: f(-2, 6)); ear.addLine(to: f(10, 8.5 + tw * 0.3)); ear.addQuadCurve(to: f(7.5, 3), control: f(6.8, 5.6)); ear.addQuadCurve(to: f(6, -2), control: f(5, 0.6)); ear.addQuadCurve(to: f(-2, -5), control: f(2, -2.6))
            ear.closeSubpath()
            fill(ear, C.wing, from: Vec(x: f(0, 8).x, y: f(0, 8).y), to: Vec(x: f(0, -4).x, y: f(0, -4).y), line: C.wingLine)
        }
    }

    func dragonFace(_ e: Elf) {
        onHead(e) {
            dot(onFace(e, 0, -11), 10.4, 6.8, C.belly[0])
            for (a, y) in [(-0.5, 10.5), (-0.28, 13), (0.52, 10.2)] { dot(onFace(e, a, y), 1.7, 1.2, rgb(0x1C8577, 0.35)) }
        }
    }

    // MARK: Snow worker

    func hardHat(_ e: Elf) {
        func h(_ x: Double, _ y: Double) -> Vec { e.head(Vec(x: x, y: y)) }
        let yaw = e.face, p = CGMutablePath()
        p.move(to: h(-20.5, 8).cg)
        p.addCurve(to: h(20.5, 8).cg, control1: h(-19.5, 31).cg, control2: h(19.5, 31).cg)
        p.addQuadCurve(to: h(-20.5, 8).cg, control: h(yaw * 2, 13).cg)
        fill(p, C.hat, from: h(-8, 25), to: h(10, 8), line: C.hatLine)
        ctx.saveGState()
        ctx.addPath(p); ctx.clip()
        for x in [-6.5, 0, 6.5] { // ridges
            let k = CGMutablePath()
            k.move(to: h(x + yaw * 8, 9).cg); k.addQuadCurve(to: h(x * 0.5 + yaw * 3, 26).cg, control: h(x * 1.1 + yaw * 8, 20).cg)
            stroke(k, rgb(0xB87408, 0.35), 2.6); stroke(k, rgb(0xFFF2B0, 0.8), 1.3)
        }
        glow(h(-8, 20), 9, rgb(0xFFFFFF, 0.45))
        ctx.restoreGState()
        let brim = CGMutablePath()
        brim.move(to: h(-22 + yaw * 2, 7.6).cg); brim.addQuadCurve(to: h(22 + yaw * 3, 7.6).cg, control: h(yaw * 5, 13).cg)
        stroke(brim, C.hatLine, 4.4); stroke(brim, rgb(0xFFCB3D), 3.2)
        let lamp = h(yaw * 13, 15.5)
        glow(lamp, 9, rgb(0xFFFBD0, 0.55)); dot(lamp, 3.2, 3.2, rgb(0x6A6F7A)); dot(lamp, 2.4, 2.4, rgb(0xFFFDE8))
    }

    /// Pushed along the ground while clearing snow, otherwise resting on the ground beside the worker
    func shovel(_ e: Elf) {
        let s: Double = e.pose.yaw >= 0 ? 1 : -1, k = e.pose.push, grip = e.hand(e.pose.yaw >= 0 ? 0 : 1)
        let blade = mix(Vec(x: grip.x - s * 5, y: 9), Vec(x: s * 31, y: 3), k), d = blade - grip, u = d * (1 / max(d.length, 0.01)), n = Vec(x: -u.y, y: u.x)
        let pole = CGMutablePath()
        pole.move(to: (grip - u * 7).cg); pole.addLine(to: blade.cg)
        stroke(pole, rgb(0x5A3A1E), 3.2); stroke(pole, rgb(0xC58B52), 1.9)
        let p = CGMutablePath(), tip = blade + u * 9
        p.move(to: (blade + n * 6.5).cg); p.addQuadCurve(to: (tip + n * 7.5).cg, control: (mix(blade, tip, 0.5) + n * 8).cg)
        p.addQuadCurve(to: (tip - n * 7.5).cg, control: (tip + u * 1.5).cg); p.addQuadCurve(to: (blade - n * 6.5).cg, control: (mix(blade, tip, 0.5) - n * 8).cg)
        p.closeSubpath()
        fill(p, [rgb(0xF2665A), rgb(0xB92C36)], from: blade + n * 6, to: blade - n * 6, line: rgb(0x6E1620, 0.7))
        let edge = CGMutablePath()
        edge.move(to: (tip + n * 7).cg); edge.addQuadCurve(to: (tip - n * 7).cg, control: (tip + u * 1.5).cg)
        stroke(edge, rgb(0xE8EDF2), 1.7)
    }
}
