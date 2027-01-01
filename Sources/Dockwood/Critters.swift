import CoreGraphics
import Foundation

/// Parts specific to the frost elf, fox and penguin
extension ElfRenderer {
    // MARK: Frost elf

    func twinTails(_ e: Elf) {
        for chain in [e.tails[0], e.tails[1]] {
            let w = Vec(x: e.x, y: e.height), c = chain.p.map { $0 - w }
            fill(tube(c, widths: [3.2, 5.6, 4.6, 0.7]), C.hair, from: c[0], to: c[3], line: C.hairLine, width: 0.7)
            let s = CGMutablePath()
            curve([c[0] + Vec(x: -1, y: 0), c[1] + Vec(x: -1.4, y: 0), c[2] + Vec(x: -0.6, y: 0)], into: s, move: true)
            stroke(s, C.hairShine, 0.9)
            dot(c[0], 3, 3, C.scarfLine); dot(c[0], 2.5, 2.5, C.scarfMain) // hair tie
        }
    }

    func hairPin(_ e: Elf) {
        let c = e.head(Vec(x: -9 + e.face * 6, y: 13.5))
        ctx.saveGState()
        ctx.translateBy(x: c.x - 6.5, y: c.y - 6.5)
        Snowflake.draw(1, in: ctx, size: 13)
        ctx.restoreGState()
    }

    // MARK: Fox

    func foxTail(_ e: Elf) {
        let w = Vec(x: e.x, y: e.height), c = e.tails[0].p.map { $0 - w }
        fill(tube(c, widths: [2.6, 6.8, 7.4, 1]), C.skin, from: c[1], to: c[2] + Vec(x: 6, y: 0), line: C.skinLine)
        let a = mix(c[2], c[3], 0.12)
        fill(tube([a, mix(c[2], c[3], 0.5), c[3]], widths: [6.6, 5, 0.9]), [rgb(0xFFFBF2), rgb(0xF2DFC6)], from: a, to: c[3])
    }

    func foxEars(_ e: Elf) {
        for i in 0...1 {
            let s = e.side(i), th = e.faceTheta
            let x = s * 12.5 * cos(th) - e.face * 1.5
            let tw = max(0, sin(e.time * 0.9 + Double(i) * 1.7) - 0.95) * sin(e.time * 30) * 26
            func h(_ dx: Double, _ y: Double) -> Vec { e.head(Vec(x: x + s * dx, y: y)) }
            func ear(_ k: Double, _ low: Double) -> CGPath {
                let p = CGMutablePath()
                p.move(to: h(-8 * k, low).cg)
                p.addQuadCurve(to: h(4.5 + tw * 0.3, 11 + 19 * k).cg, control: h(-3.5 * k, 11 + 13 * k).cg)
                p.addQuadCurve(to: h(8 * k, low - 4).cg, control: h(9.5 * k, 11 + 9 * k).cg)
                p.closeSubpath()
                return p
            }
            let outer = ear(1, 10)
            fill(outer, C.skin, from: h(0, 24), to: h(0, 8), line: C.skinLine)
            ctx.saveGState()
            ctx.addPath(outer); ctx.clip()
            glow(h(4.5, 30), 9, rgb(0x4A2B22, 0.95))
            ctx.restoreGState()
            fill(ear(0.58, 11), [rgb(0xFFF1DE), rgb(0xF7B69A)], from: h(0, 22), to: h(0, 10))
        }
    }

    func foxFace(_ e: Elf) {
        ctx.saveGState()
        ctx.addPath(headPath(e)); ctx.clip()
        let cream = rgb(0xFFF6E8)
        for s in [-1.0, 1.0] { let c = onFace(e, s * 0.62, -11.5); dot(c, 10, 7.6, cream) }
        dot(onFace(e, 0, -11), 7, 6.4, cream)
        for s in [-1.0, 1.0] { dot(onFace(e, s * 0.33, 5.6), 2, 1.3, cream) } // brow spots
        ctx.restoreGState()
        // Tuft of fur on the forehead
        let p = CGMutablePath(), y = e.face * 5
        func h(_ x: Double, _ v: Double) -> CGPoint { e.head(Vec(x: x + y, y: v)).cg }
        p.move(to: h(-6, 17)); p.addQuadCurve(to: h(-3.5, 9.5), control: h(-5.5, 12)); p.addQuadCurve(to: h(-0.6, 12), control: h(-2, 11))
        p.addQuadCurve(to: h(1.4, 7.8), control: h(0, 9.5)); p.addQuadCurve(to: h(6, 17), control: h(4.6, 11)); p.addQuadCurve(to: h(-6, 17), control: h(0, 22.5))
        fill(p, [rgb(0xFFC78A), rgb(0xF59A4E)], from: e.head(Vec(x: 0, y: 18)), to: e.head(Vec(x: 0, y: 8)), line: rgb(0x9C4715, 0.3), width: 0.6)
    }

    // MARK: Penguin

    func penguinBody(_ e: Elf) {
        func t(_ x: Double, _ y: Double) -> CGPoint { e.torso(Vec(x: x, y: y)).cg }
        func egg(_ w: Double, _ top: Double, _ low: Double, _ dx: Double) -> CGPath {
            let p = CGMutablePath()
            p.move(to: t(dx, top))
            p.addCurve(to: t(w + dx, 3), control1: t(w * 0.75 + dx, top), control2: t(w + dx, 11))
            p.addCurve(to: t(dx, low), control1: t(w + dx, low * 0.6), control2: t(w * 0.6 + dx, low))
            p.addCurve(to: t(-w + dx, 3), control1: t(-w * 0.6 + dx, low), control2: t(-w + dx, low * 0.6))
            p.addCurve(to: t(dx, top), control1: t(-w + dx, 11), control2: t(-w * 0.75 + dx, top))
            return p
        }
        let outer = egg(15, 23, -9, 0)
        fill(outer, C.tunic, from: e.torso(Vec(x: -5, y: 20)), to: e.torso(Vec(x: 7, y: -8)), line: C.skinLine)
        ctx.saveGState()
        ctx.addPath(outer); ctx.clip()
        fill(egg(11, 20, -8, e.pose.yaw * 4.5), C.belly, from: e.torso(Vec(x: -3, y: 16)), to: e.torso(Vec(x: 4, y: -9)))
        ctx.restoreGState()
    }

    func flipper(_ e: Elf, _ i: Int) {
        let s = e.shoulder(i) + Vec(x: e.side(i) * 3.5 * cos(e.theta), y: 0), h = e.hand(i) + Vec(x: e.side(i) * 2.5, y: 0)
        let m = mix(s, h, 0.5) + Vec(x: e.side(i) * 1.6, y: 0)
        fill(tube([s, m, h], widths: [3.4, 4.1, 1.8]), [rgb(0x4D6194), rgb(0x2B3A66)], from: s, to: h, line: C.skinLine)
    }

    func penguinFace(_ e: Elf) {
        ctx.saveGState()
        ctx.addPath(headPath(e)); ctx.clip()
        let white = rgb(0xFDFEFF)
        for s in [-1.0, 1.0] { dot(onFace(e, s * 0.4, -2.2), 8.6, 9, white) } // heart-shaped white face
        dot(onFace(e, 0, -9.5), 12.5, 7, white)
        ctx.restoreGState()
    }

    func beak(_ e: Elf) {
        let c = onFace(e, 0, -7.6), o = e.pose.mouth * 3.2, tip = e.face * 3
        func shape(_ dy: Double, _ h: Double) -> CGPath {
            let p = CGMutablePath()
            p.move(to: (c + Vec(x: -3.8, y: dy)).cg)
            p.addQuadCurve(to: (c + Vec(x: 3.8, y: dy)).cg, control: (c + Vec(x: tip, y: dy + h)).cg)
            p.addQuadCurve(to: (c + Vec(x: -3.8, y: dy)).cg, control: (c + Vec(x: tip, y: dy - 3.4)).cg)
            return p
        }
        if o > 0.4 { fill(shape(-o * 0.6, 1), [rgb(0xE07A24), rgb(0xC45F18)], from: c, to: c + Vec(x: 0, y: -4), line: C.bootLine, width: 0.5) }
        fill(shape(0, 4.6), C.boot, from: c + Vec(x: 0, y: 2.4), to: c + Vec(x: 0, y: -2), line: C.bootLine, width: 0.6)
    }

    func beanie(_ e: Elf) {
        func h(_ x: Double, _ y: Double) -> Vec { e.head(Vec(x: x, y: y)) }
        let pom = mix(h(0, 26), e.hat.p[1] - Vec(x: e.x, y: e.height), 0.45)
        let p = CGMutablePath()
        p.move(to: h(-20.6, 7).cg)
        p.addCurve(to: h(20.6, 7).cg, control1: h(-18, 30).cg, control2: h(18, 30).cg)
        p.addQuadCurve(to: h(-20.6, 7).cg, control: h(e.face * 2, 13).cg)
        fill(p, C.hat, from: h(-8, 24), to: h(10, 6), line: C.hatLine)
        ctx.saveGState()
        ctx.addPath(p); ctx.clip()
        for x in [-14.0, -7, 0, 7, 14] { // knit texture
            let k = CGMutablePath()
            k.move(to: h(x + e.face * 3, 8).cg); k.addQuadCurve(to: h(x * 0.25, 25).cg, control: h(x + e.face * 2, 19).cg)
            stroke(k, rgb(0xFFD0C4, 0.4), 1.1)
        }
        glow(h(-7, 19), 10, rgb(0xFFF0E8, 0.4))
        ctx.restoreGState()
        let brim = CGMutablePath()
        brim.move(to: h(-20.4, 7).cg); brim.addQuadCurve(to: h(20.4, 7).cg, control: h(e.face * 2, 13.4).cg)
        stroke(brim, C.hatLine, 6.2); stroke(brim, rgb(0xFFF4EC), 5.1)
        dot(pom, 5.6, 5.4, rgb(0xD9C4BC, 0.9)); dot(pom, 5.1, 4.9, rgb(0xFFF7F2)); glow(pom + Vec(x: 1.5, y: -2), 4, rgb(0xE8C9C0, 0.6))
    }

    // MARK: Snow

    func heldBall(_ e: Elf) {
        let h = e.hand(e.throwArm) + Vec(x: 0, y: 3)
        if e.toy { return drawToy(ctx, at: h.cg) }
        dot(h, 4.9, 4.9, rgb(0x9DB6D6, 0.8)); dot(h, 4.4, 4.4, rgb(0xFFFFFF)); dot(h + Vec(x: 1, y: -1.4), 2.6, 2.2, rgb(0xDCE8F7))
    }

    /// Snow left behind after a snowball hit
    func stuckSnow(_ e: Elf) {
        ctx.saveGState()
        ctx.setAlpha(min(1, e.snowed))
        for (x, y, r) in [(-9.0, 14.0, 4.6), (-3, 16, 5.6), (4, 14.6, 4.4), (9.5, 11.5, 2.4), (-14, 9.5, 2)] {
            let c = e.head(Vec(x: x, y: y))
            dot(c + Vec(x: 0.3, y: -0.8), r, r * 0.8, rgb(0xB9CDE6)); dot(c, r * 0.95, r * 0.75, rgb(0xFFFFFF))
        }
        ctx.restoreGState()
    }
}
