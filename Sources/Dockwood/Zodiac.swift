import CoreGraphics
import Foundation

/// Parts specific to the animals of the Chinese zodiac (the bunny and the dragon live in MoreCritters.swift)
extension ElfRenderer {
    private func path(_ move: CGPoint, _ curves: [(CGPoint, CGPoint)], close: Bool = true) -> CGMutablePath { // (to, control)
        let p = CGMutablePath(); p.move(to: move)
        for c in curves { p.addQuadCurve(to: c.0, control: c.1) }
        if close { p.closeSubpath() }
        return p
    }
    private func chain(_ e: Elf) -> [Vec] { let w = Vec(x: e.x, y: e.height); return e.tails[0].p.map { $0 - w } }

    // MARK: Behind the body

    func zodiacTail(_ e: Elf) {
        switch C.species {
        case .rat:
            fill(tube(chain(e), widths: [1.9, 1.6, 1.2, 0.6]), [rgb(0xF9C3C6), rgb(0xE39AA4)], from: Vec(x: 0, y: 24), to: Vec(x: 0, y: 4), line: rgb(0x9C5C6C, 0.55), width: 0.7)
        case .ox:
            let c = chain(e)
            fill(tube(c, widths: [2, 1.7, 1.4, 1.2]), C.skin, from: c[0], to: c[3], line: C.skinLine, width: 0.7)
            tuft(c[3], c[3] - c[2], 4, [rgb(0x6B4A3A), rgb(0x3A251C)])
        case .horse:
            let c = chain(e)
            fill(tube(c, widths: [2.4, 5.2, 5, 0.8]), C.hair, from: c[0], to: c[3], line: C.hairLine, width: 0.7)
            for d in [-1.6, 1.4] { let s = CGMutablePath(); curve([c[0] + Vec(x: d * 0.4, y: 0), c[1] + Vec(x: d, y: 0), c[2] + Vec(x: d, y: 0)], into: s, move: true); stroke(s, C.hairShine, 0.8) }
        case .tiger:
            let c = chain(e), t = tube(c, widths: [3.1, 3, 2.9, 2.5])
            fill(t, C.skin, from: c[1] + Vec(x: 0, y: 5), to: c[1] - Vec(x: 0, y: 5), line: C.skinLine)
            dot(c[3], 2.5, 2.5, rgb(0x4A2A1E))
            ctx.saveGState(); ctx.addPath(t); ctx.clip()
            for (i, k) in [(0, 0.6), (1, 0.15), (1, 0.7), (2, 0.25), (2, 0.85)] {
                let m = mix(c[i], c[i + 1], k), d = c[i + 1] - c[i], n = Vec(x: -d.y, y: d.x) * (4 / max(d.length, 0.01)), s = CGMutablePath()
                s.move(to: (m + n).cg); s.addLine(to: (m - n).cg); stroke(s, rgb(0x4A2A1E), 1.9)
            }
            ctx.restoreGState()
        case .monkey:
            let c = chain(e), s: Double = c[3].x < c[0].x ? 1 : -1, m = c[3] + Vec(x: s * 4.2, y: 0), p = CGMutablePath() // rolled up at the end
            curve(c, into: p, move: true)
            p.addArc(center: m.cg, radius: 4.2, startAngle: s > 0 ? .pi : 0, endAngle: s > 0 ? -.pi * 0.45 : .pi * 1.45, clockwise: s > 0)
            stroke(p, C.skinLine, 4.4); stroke(p, C.skin[1], 3.2)
        case .dog:
            let c = chain(e)
            fill(tube(Array(c[0...2]), widths: [3.2, 4, 1.4]), C.skin, from: c[2], to: c[0], line: C.skinLine)
            dot(mix(c[1], c[2], 0.75), 2, 2, rgb(0xFFFFFF, 0.9))
        case .pig:
            let o = e.hip + Vec(x: -e.pose.yaw * 12, y: 3), s: Double = e.pose.yaw >= 0 ? -1 : 1, p = CGMutablePath()
            p.move(to: o.cg); p.addCurve(to: (o + Vec(x: s * 6, y: 2)).cg, control1: (o + Vec(x: s * 4, y: 7)).cg, control2: (o + Vec(x: s * 8, y: 6)).cg)
            p.addCurve(to: (o + Vec(x: s * 8.5, y: 5)).cg, control1: (o + Vec(x: s * 4, y: -1)).cg, control2: (o + Vec(x: s * 7.5, y: 0)).cg)
            stroke(p, C.skinLine, 3); stroke(p, C.skin[1], 2)
        case .goat: puffTail(e, 4.2)
        case .rooster: plumes(e)
        default: break
        }
    }

    private func tuft(_ at: Vec, _ along: Vec, _ r: Double, _ c: [CGColor]) {
        let u = along * (1 / max(along.length, 0.01)), n = Vec(x: -u.y, y: u.x)
        let p = path((at - u * 1.5).cg, [((at + u * r * 2).cg, (at + n * r * 1.1 + u * r * 0.4).cg), ((at - u * 1.5).cg, (at - n * r * 1.1 + u * r * 0.4).cg)])
        fill(p, c, from: at, to: at + u * r * 2, line: rgb(0x2A1913, 0.5), width: 0.6)
    }

    /// Arched tail feathers
    private func plumes(_ e: Elf) {
        let s: Double = e.back >= 0 ? -1 : 1, o = e.hip + Vec(x: s * 6, y: 3), w = sin(e.time * 1.7) * 0.7 + e.pose.gait * sin(e.phase * 4 * .pi)
        let all: [(Double, Double, UInt32, UInt32)] = [(21, 9, 0xF2A33A, 0xC8642A), (22, 16, 0x3E9C8C, 0x1C5A5E), (18, 23, 0x4A6FC8, 0x263A82), (11, 27, 0xE2574C, 0x9C2836)]
        for (i, f) in all.enumerated() {
            let tip = o + Vec(x: s * f.0, y: f.1 - 7 + w * Double(i) * 0.5)
            let p = path(o.cg, [(tip.cg, (o + Vec(x: s * f.0 * 0.45, y: f.1 + 6)).cg), (o.cg, (o + Vec(x: s * f.0 * 0.55, y: f.1 - 5)).cg)])
            fill(p, [rgb(f.2), rgb(f.3)], from: o + Vec(x: 0, y: f.1), to: tip, line: rgb(0x2B2440, 0.45), width: 0.7)
        }
    }

    // MARK: Snake

    /// Coils instead of legs; they hang down while seated or in the air
    func coils(_ e: Elf) {
        let c = chain(e), loose = max(e.pose.sit, min(1, e.pose.air * 2.4)), line = C.skinLine
        func band(_ p: CGPath, _ a: Vec, _ b: Vec) { fill(p, C.skin, from: a, to: b, line: line) }
        if loose > 0.5 {
            let h = e.hip, s = sin(e.time * 2.2) * 3
            let p = [h + Vec(x: 0, y: 2), h + Vec(x: 2 + s * 0.3, y: -7), h + Vec(x: -2 + s * 0.8, y: -14), h + Vec(x: 3 + s * 1.5, y: -20)]
            return band(tube(p, widths: [9, 7.2, 4.8, 1]), h, h + Vec(x: 0, y: -20))
        }
        band(tube(c, widths: [5, 4, 2.7, 0.7]), c[0] + Vec(x: 0, y: 5), c[0] - Vec(x: 0, y: 4))
        let wave = sin(e.phase * 2 * .pi) * 2.6 * e.pose.gait, x = e.hip.x
        for (i, r) in [(0, 13.5), (1, 11.5), (2, 9.2)] {
            let m = Vec(x: x + wave * [1, -0.7, 0.3][i], y: [3.4, 8, 12.2][i])
            let b = CGPath(roundedRect: CGRect(x: m.x - r, y: m.y - 3.6, width: r * 2, height: 7.2), cornerWidth: 3.6, cornerHeight: 3.6, transform: nil)
            band(b, m + Vec(x: 0, y: 4), m - Vec(x: 0, y: 4))
            let f = e.pose.yaw * 4 // lighter belly scales show on the inside of each turn
            for q in -1...1 { dot(m + Vec(x: Double(q) * r * 0.5 + f, y: 0.6), 1.5, 0.95, rgb(0x5B8A2E, 0.4)) }
        }
    }

    // MARK: Ears, horns and manes, behind the face

    private func side(_ e: Elf, _ i: Int, _ out: Double) -> (Double, Double) { (e.side(i), e.side(i) * out * cos(e.faceTheta) - e.face * 2) }

    func zodiacEars(_ e: Elf) {
        func h(_ x: Double, _ y: Double) -> Vec { e.head(Vec(x: x, y: y)) }
        switch C.species {
        case .rat:
            for i in 0...1 {
                let (_, x) = side(e, i, 17), c = h(x, 15 + twitch(e, i) * 0.12)
                dot(c, 10.7, 10.5, C.skinLine); dot(c, 10, 9.8, C.skin[0]); glow(c + Vec(x: 2, y: -4), 10, C.skin[1]); dot(c + Vec(x: 0, y: -0.6), 6.8, 6.7, rgb(0xF7BBC4))
            }
        case .tiger:
            for i in 0...1 {
                let (_, x) = side(e, i, 14), c = h(x, 14.5 + twitch(e, i) * 0.15)
                dot(c, 7, 6.9, C.skinLine); dot(c, 6.3, 6.2, rgb(0x4A2A1E)); dot(c + Vec(x: 0, y: -1.2), 5, 4.8, C.skin[0]); dot(c + Vec(x: 0, y: -1.6), 3.3, 3.1, rgb(0xFFF1DC))
            }
        case .ox:
            for i in 0...1 {
                let (s, x) = side(e, i, 12)
                let horn = path(h(x - s * 4, 12).cg, [(h(x + s * 10.5, 27).cg, h(x + s * 9, 14).cg), (h(x + s * 3.5, 11).cg, h(x + s * 15, 11).cg)])
                fill(horn, [rgb(0xFFF8E6), rgb(0xD9BE92)], from: h(x + s * 8, 27), to: h(x, 11), line: rgb(0x7E6238, 0.65))
                let (_, b) = side(e, i, 17); leafEar(e, b, 4, s, 13.5, -1 + twitch(e, i) * 0.3)
            }
        case .goat:
            for i in 0...1 { let (s, b) = side(e, i, 17); leafEar(e, b, 1, s, 11, -5 + twitch(e, i) * 0.3) }
        case .horse:
            let y = e.face * 4, m = path(h(-14 - y, 15).cg, [(h(0 - y, 23).cg, h(-10 - y, 23).cg), (h(15 - y, 13).cg, h(13 - y, 22).cg), (h(19 - y, -13).cg, h(25 - y, 2).cg), (h(-19 - y, -13).cg, h(0 - y, -20).cg), (h(-14 - y, 15).cg, h(-25 - y, 2).cg)])
            fill(m, C.hair, from: h(0, 20), to: h(0, -16), line: C.hairLine)
            for i in 0...1 {
                let (s, x) = side(e, i, 11), t = twitch(e, i) * 0.2
                func ear(_ k: Double) -> CGPath { path(h(x - s * 4.5 * k, 13).cg, [(h(x + s * (3 + t), 15 + 14 * k).cg, h(x - s * 5 * k, 15 + 8 * k).cg), (h(x + s * 5.5 * k, 11).cg, h(x + s * 8 * k, 15 + 6 * k).cg)]) }
                fill(ear(1), C.skin, from: h(x, 28), to: h(x, 12), line: C.skinLine); fill(ear(0.58), [rgb(0xF6CDB4), rgb(0xC98A70)], from: h(x, 24), to: h(x, 12))
            }
        case .monkey:
            for i in 0...1 {
                let (_, x) = side(e, i, 20), c = h(x, 0.5 + twitch(e, i) * 0.1)
                dot(c, 7.2, 7.6, C.skinLine); dot(c, 6.5, 6.9, C.skin[0]); dot(c, 4.2, 4.6, rgb(0xFBCFAC))
            }
        case .pig:
            for i in 0...1 { // folded over at the tip
                let (s, x) = side(e, i, 13), t = twitch(e, i) * 0.25
                let p = path(h(x - s * 7, 13).cg, [(h(x + s * 1, 23).cg, h(x - s * 5, 21).cg), (h(x + s * 12, 11 + t).cg, h(x + s * 9, 22).cg), (h(x + s * 4, 9).cg, h(x + s * 7, 13).cg)])
                fill(p, [C.skin[0], rgb(0xEE8C9E)], from: h(x, 23), to: h(x + s * 8, 9), line: C.skinLine)
            }
        case .rooster:
            for (x, y, r) in [(-6.5, 18.0, 4.4), (0, 21.5, 5.4), (6.5, 18.4, 4.2)] { // comb
                let c = h(x - e.face * 3, y); dot(c, r + 0.6, r + 1.4, rgb(0x8E1F2A, 0.6)); dot(c, r, r + 0.8, rgb(0xE9463F)); glow(c + Vec(x: -1, y: 2), r, rgb(0xFFA08C, 0.7))
            }
        default: break
        }
    }

    /// Ear sticking out sideways
    private func leafEar(_ e: Elf, _ bx: Double, _ by: Double, _ s: Double, _ l: Double, _ dy: Double) {
        func h(_ x: Double, _ y: Double) -> Vec { e.head(Vec(x: bx + s * x, y: by + y)) }
        func ear(_ k: Double) -> CGPath { path(h(-2, 4 * k).cg, [(h(l * k, dy).cg, h(l * 0.55, 6.5 * k).cg), (h(-2, -4 * k).cg, h(l * 0.55, dy - 6 * k).cg)]) }
        fill(ear(1), C.skin, from: h(3, 5), to: h(3, -6), line: C.skinLine); fill(ear(0.6), [rgb(0xFBD3C4), rgb(0xE9A798)], from: h(3, 4), to: h(3, -4))
    }

    // MARK: Markings on the face

    func zodiacFace(_ e: Elf) {
        func h(_ x: Double, _ y: Double) -> Vec { e.head(Vec(x: x, y: y)) }
        func mark(_ a: (Double, Double), _ b: (Double, Double), _ c: CGColor, _ w: Double) { let p = CGMutablePath(); p.move(to: onFace(e, a.0, a.1).cg); p.addLine(to: onFace(e, b.0, b.1).cg); stroke(p, c, w) }
        switch C.species {
        case .rat:
            onHead(e) { dot(onFace(e, 0, -10.5), 9, 6.4, rgb(0xFBF6F4)) }
        case .ox:
            onHead(e) { dot(onFace(e, 0, -11.5), 13, 7.4, rgb(0xF6D3BF)); dot(onFace(e, 0, 9), 4.4, 9, rgb(0xFFF3E4, 0.9)) }
            lock(e, [rgb(0x7A5443), rgb(0x472E23)], rgb(0x2E1C14, 0.5))
        case .tiger:
            let ink = rgb(0x4A2A1E)
            onHead(e) {
                for s in [-1.0, 1.0] { dot(onFace(e, s * 0.5, -11.5), 8.5, 6, rgb(0xFFF6E8)) }
                dot(onFace(e, 0, -10.5), 7, 5.6, rgb(0xFFF6E8))
                mark((-0.2, 14.5), (0.2, 14.5), ink, 1.8); mark((-0.26, 11.2), (0.26, 11.2), ink, 1.8); mark((-0.15, 8), (0.15, 8), ink, 1.6); mark((0, 16), (0, 7.5), ink, 1.5)
                for s in [-1.0, 1.0] { for y in [0.5, -3.6, -7.6] { mark((s * 0.98, y), (s * 1.5, y + 1.4), ink, 1.9) } }
            }
        case .snake:
            onHead(e) {
                dot(onFace(e, 0, -12), 13, 7, C.belly[0])
                for (a, y, r) in [(0.0, 13.0, 3.4), (-0.42, 10.5, 2.4), (0.42, 10.5, 2.4), (-0.95, 5, 1.9), (0.95, 5, 1.9)] { dot(onFace(e, a, y), r, r * 0.72, rgb(0x4F8230, 0.55)) }
            }
            let t = max(0, sin(e.time * 1.1) - 0.72) / 0.28 * (0.8 + 0.2 * sin(e.time * 30)) // flicks the tongue now and then
            if t > 0.05, e.pose.mouth < 0.3 {
                let m = onFace(e, 0, -10.6), d = Vec(x: e.face * 3, y: -5.5) * t, p = CGMutablePath()
                p.move(to: m.cg); p.addLine(to: (m + d).cg); for s in [-1.0, 1.0] { p.move(to: (m + d).cg); p.addLine(to: (m + d + Vec(x: s * 1.6, y: -2) * t).cg) }
                stroke(p, rgb(0xE2455A), 1.1)
            }
        case .horse:
            onHead(e) {
                let b = path(onFace(e, -0.16, 19).cg, [(onFace(e, -0.13, -6).cg, onFace(e, -0.02, 6).cg), (onFace(e, 0.13, -6).cg, onFace(e, 0, -9).cg), (onFace(e, 0.16, 19).cg, onFace(e, 0.02, 6).cg)])
                ctx.addPath(b); ctx.setFillColor(rgb(0xFFF6EA)); ctx.fillPath(); dot(onFace(e, 0, -12), 11.5, 7, rgb(0xE9BE9C))
            }
            let y = e.face * 5
            let f = path(h(-7 + y, 19).cg, [(h(-9 + y, 7).cg, h(-12 + y, 13).cg), (h(-2 + y, 9).cg, h(-5 + y, 10).cg), (h(3 + y, 4.5).cg, h(0 + y, 8).cg), (h(9 + y, 18).cg, h(9 + y, 10).cg), (h(-7 + y, 19).cg, h(1 + y, 25).cg)])
            fill(f, C.hair, from: h(0, 21), to: h(0, 5), line: C.hairLine, width: 0.7)
        case .goat:
            // Woolly cap, then curled horns on top of it
            let y = e.face * 3, puffs: [(Double, Double, Double)] = [(-17, 7, 5.4), (17, 7, 5.4), (-14, 13, 6), (14, 13, 6), (-8, 17.5, 6.4), (8, 17.5, 6.4), (0, 19.5, 6.8), (-5, 11.5, 5.2), (4.5, 11, 5.4)]
            for (x, v, r) in puffs { dot(h(x + y, v), r + 0.7, r + 0.6, rgb(0xB5A78E, 0.8)) }
            for (x, v, r) in puffs { let c = h(x + y, v); dot(c, r, r * 0.97, rgb(0xFFFDF7)); glow(c + Vec(x: 1.4, y: -2.4), r, rgb(0xE2D8C4, 0.8)) }
            for i in 0...1 {
                let (s, x) = side(e, i, 15.5), c = h(x, 11), p = CGMutablePath(), pts = (0...14).map { q -> Vec in let t = Double(q) / 14, a = 2.3 - t * 5.4, r = 8.6 - 5.4 * t; return c + Vec(x: s * (cos(a) * r + 1), y: sin(a) * r) }
                curve(pts, into: p, move: true); stroke(p, rgb(0x6E5230, 0.8), 5.6); stroke(p, rgb(0xCFA76C), 4.3)
                for q in stride(from: 2, to: 13, by: 3) { let d = pts[q + 1] - pts[q - 1], n = Vec(x: -d.y, y: d.x) * (2 / max(d.length, 0.01)), r = CGMutablePath(); r.move(to: (pts[q] + n).cg); r.addLine(to: (pts[q] - n).cg); stroke(r, rgb(0x8C683A, 0.7), 0.8) }
            }
        case .monkey:
            onHead(e) { for s in [-1.0, 1.0] { dot(onFace(e, s * 0.38, -0.5), 9, 8.4, rgb(0xFFE0C2)) }; dot(onFace(e, 0, -9.5), 13, 7.4, rgb(0xFFE0C2)) }
            lock(e, [rgb(0xA8744C), rgb(0x7A4D30)], C.skinLine)
        case .rooster:
            for s in [-1.0, 1.0] { let c = onFace(e, s * 0.14, -14.5) + Vec(x: 0, y: sin(e.time * 2 + s) * 0.3); dot(c, 2.9, 4.1, rgb(0x8E1F2A, 0.6)); dot(c, 2.4, 3.6, rgb(0xE9463F)) } // wattles
        case .dog:
            onHead(e) {
                let c = onFace(e, 0.42, -1); dot(c, 8.6, 9.4, rgb(0xC98A50)); dot(onFace(e, 0, -11), 9.5, 6.6, rgb(0xFFFFFF))
            }
            for i in 0...1 { // soft ears hanging down, swinging a little
                let (s, x) = side(e, i, 16), sw = sin(e.phase * 4 * .pi) * e.pose.gait * 1.5 + twitch(e, i) * 0.15 + e.pose.air * 5
                let p = path(h(x - s * 7, 14).cg, [(h(x + s * 6, 11).cg, h(x + s * 1, 18).cg), (h(x + s * (7 + sw), -8 + sw).cg, h(x + s * (13 + sw), 2).cg), (h(x + s * 0.5, -2).cg, h(x + s * (1 + sw), -10).cg), (h(x - s * 7, 14).cg, h(x, 7).cg)])
                fill(p, [rgb(0xC98A50), rgb(0x8E5A2E)], from: h(x, 15), to: h(x, -8), line: rgb(0x5C3616, 0.6))
            }
        default: break
        }
    }

    /// Tuft of hair on the forehead
    private func lock(_ e: Elf, _ c: [CGColor], _ line: CGColor) {
        let y = e.face * 5
        func h(_ x: Double, _ v: Double) -> CGPoint { e.head(Vec(x: x + y, y: v)).cg }
        let p = path(h(-8, 17), [(h(-5, 9.5), h(-8, 12)), (h(-1, 12), h(-3, 11)), (h(2, 8), h(0, 9.5)), (h(8, 17), h(7, 11)), (h(-8, 17), h(0, 24))])
        fill(p, c, from: e.head(Vec(x: 0, y: 19)), to: e.head(Vec(x: 0, y: 8)), line: line, width: 0.6)
    }

    /// Returns false for an ordinary nose
    func zodiacNose(_ e: Elf, _ nose: Vec) -> Bool {
        func shiny(_ rx: Double, _ ry: Double, _ c: CGColor) { dot(nose, rx, ry, c); dot(nose + Vec(x: -rx * 0.3, y: ry * 0.35), rx * 0.28, ry * 0.25, rgb(0xFFFFFF, 0.75)) }
        func whiskers(_ c: CGColor) {
            for s in [-1.0, 1.0] { for d in [0.9, -1.1] {
                let a = onFace(e, s * 0.52, -9 + d), p = CGMutablePath(); p.move(to: a.cg); p.addLine(to: (a + Vec(x: s * 9, y: d * 1.3)).cg); stroke(p, c, 0.6)
            } }
        }
        func nostrils(_ gap: Double, _ v: Double, _ c: CGColor) { for s in [-1.0, 1.0] { dot(onFace(e, s * gap, v), 1, 0.8, c) } }
        switch C.species {
        case .rat:
            whiskers(rgb(0x5E5870, 0.6)); shiny(2, 1.6, rgb(0xEE7F92))
            let t = onFace(e, 0, -11.6) // front teeth
            ctx.setFillColor(rgb(0xFFFFFF)); ctx.fill(CGRect(x: t.x - 1.5, y: t.y - 1.6, width: 3, height: 2.4)); let m = CGMutablePath(); m.move(to: CGPoint(x: t.x, y: t.y - 1.6)); m.addLine(to: CGPoint(x: t.x, y: t.y + 0.8)); stroke(m, rgb(0xB9A9B4), 0.4)
        case .tiger: whiskers(rgb(0xFFFFFF, 0.85)); shiny(2.2, 1.5, rgb(0xE4707C))
        case .ox: nostrils(0.15, -8.2, rgb(0x8C5648))
        case .horse: nostrils(0.17, -8.4, rgb(0x7E4B36))
        case .snake: nostrils(0.06, -7.2, rgb(0x4F7A2C, 0.8))
        case .monkey: nostrils(0.05, -7.2, rgb(0x9A6244))
        case .goat: shiny(1.7, 1.2, rgb(0xC77B72))
        case .dog: shiny(2.9, 2.1, rgb(0x3A2519))
        case .pig:
            let c = onFace(e, 0, -6.6)
            dot(c, 7.1, 4.9, C.skinLine); dot(c, 6.5, 4.3, rgb(0xF997A8)); glow(c + Vec(x: -1.4, y: 1.4), 3.4, rgb(0xFFE3E6, 0.9))
            for s in [-1.0, 1.0] { dot(c + Vec(x: s * 2.4 + e.face * 0.5, y: 0.2), 1.15, 1.7, rgb(0xB4566C)) }
        default: return false
        }
        return true
    }
}
