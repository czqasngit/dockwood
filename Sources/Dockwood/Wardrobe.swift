import CoreGraphics
import Foundation

/// Clothes and accessories for the weather, drawn over the usual outfit
extension ElfRenderer {
    private static let fabrics: [Outfit.Coat: [([UInt32], UInt32)]] = [ // light, dark, outline
        .rain: [([0xFFE680, 0xF0AF22], 0x8F5C08), ([0x9FE0F5, 0x3C97C8], 0x1A5478), ([0xFFB3BF, 0xDF5C78], 0x8A2744), ([0xBCE897, 0x58A54C], 0x2A6128)],
        .puffer: [([0xFF9C84, 0xD0473F], 0x7C1F24), ([0x93BBFA, 0x3D67BE], 0x1E3A78), ([0xFFD484, 0xDD952B], 0x85530E), ([0x9CDCB6, 0x3C946B], 0x1B5640), ([0xD2B4F6, 0x8558C2], 0x4B2A82)],
        .tee: [([0xFFFFFF, 0xDFE8F2], 0x3E7FC4), ([0xFFFFFF, 0xF2E3DC], 0xE2604E), ([0xFFFDF0, 0xEFE6C4], 0xE0A020), ([0xFFFFFF, 0xDFF0E6], 0x3C9A72)],
        .pajamas: [([0x8C9BE6, 0x47539F], 0x262E68), ([0xB49AE0, 0x6A4D9E], 0x3A2566), ([0x86C4DC, 0x3C7794], 0x1B4458)],
        .floral: [([0xFFF6C9, 0xF2D675], 0x9C7A1E), ([0xD9F2C4, 0x93CC7E], 0x3F7A35), ([0xFFDDE6, 0xF3A3BB], 0x9C3E5C), ([0xD8EAFF, 0x93BCEC], 0x2F5E94), ([0xEBDCFF, 0xB99AE6], 0x5B3A92)],
    ]

    /// Colours of this character's coat: everybody has their own
    private func fabric(_ c: Outfit.Coat) -> (fill: [CGColor], line: CGColor) {
        let all = Self.fabrics[c]!, f = all[C.species.hashIndex % all.count]
        return (f.0.map { rgb($0) }, rgb(f.1, c == .tee ? 1 : 0.6))
    }
    private func inCoat(_ e: Elf) -> Outfit.Coat? { e.dressed > 0.5 ? e.outfit.coat : nil }

    func sleeve(_ e: Elf) -> (fill: CGColor, line: CGColor, short: Bool)? {
        guard C.species != .dragon, let c = inCoat(e) else { return nil }
        let f = fabric(c)
        return (mixed(f.fill), c == .tee ? rgb(0x8E9BAA, 0.8) : f.line, c == .tee)
    }
    private func mixed(_ c: [CGColor]) -> CGColor {
        let a = c[0].components!, b = c[1].components!
        return CGColor(colorSpace: c[0].colorSpace!, components: zip(a, b).map { ($0 + $1) / 2 })!
    }
    func mitten(_ e: Elf) -> Bool { e.outfit.mittens && e.dressed > 0.5 }
    func boots(_ e: Elf) -> [CGColor]? { e.outfit.boots && e.dressed > 0.5 && C.species != .penguin ? fabric(.rain).fill : nil }

    /// `path`: outline of the torso
    func coat(_ e: Elf) {
        guard let kind = e.outfit.coat, e.dressed > 0.01 else { return }
        let f = fabric(kind), round = C.species == .penguin || C.species == .dragon
        func t(_ x: Double, _ y: Double) -> Vec { e.torso(Vec(x: x, y: y)) }
        let p = gown(e, extra: (round ? 2.6 : 0) + (kind == .puffer ? 1.4 : kind == .rain ? 0.8 : 0.2), low: kind == .tee ? 1.5 : kind == .puffer ? 0 : -1, wavy: false)
        ctx.saveGState(); ctx.setAlpha(e.dressed)
        let fading = e.dressed < 1
        if fading { ctx.beginTransparencyLayer(auxiliaryInfo: nil) }
        fill(p, f.fill, from: t(-4, 20), to: t(7, -5), line: kind == .tee ? rgb(0x8E9BAA, 0.8) : f.line)
        ctx.saveGState(); ctx.addPath(p); ctx.clip()
        let mid = e.pose.yaw * 6
        func across(_ y: Double, _ sag: Double) -> CGPath { let q = CGMutablePath(); q.move(to: t(-18, y).cg); q.addQuadCurve(to: t(18, y).cg, control: t(0, y - sag).cg); return q }
        func down(_ x: Double) -> CGPath { let q = CGMutablePath(); q.move(to: t(x * 0.8, 21).cg); q.addQuadCurve(to: t(x * 1.25, -7).cg, control: t(x, 8).cg); return q }
        switch kind {
        case .rain:
            glow(t(-6, 13), 9, rgb(0xFFFFFF, 0.5))
            stroke(down(mid), f.line, 1)
            for y in [13.5, 7.5, 1.5] { dot(t(mid + 2.3, y), 1.35, 1.35, rgb(0xFFFFFF, 0.95)); dot(t(mid + 2.3, y), 0.6, 0.6, f.line) }
            for s in [-1.0, 1] { // pockets
                let q = CGMutablePath(), x = mid * 0.6 + s * 7.4
                q.move(to: t(x - 2.4, 4.2).cg); q.addLine(to: t(x + 2.4, 4.2).cg)
                stroke(q, f.line, 1.5)
            }
            let shine = CGMutablePath() // oilskin catches the light
            shine.move(to: t(-9.5, 12).cg); shine.addQuadCurve(to: t(-11, 0).cg, control: t(-11.5, 6).cg)
            stroke(shine, rgb(0xFFFFFF, 0.6), 1.3)
        case .puffer:
            for y in [14.5, 9, 3.5, -1.5] {
                ctx.saveGState(); ctx.translateBy(x: 0, y: -1.1); stroke(across(y, 2.4), rgb(0xFFFFFF, 0.3), 1.6); ctx.restoreGState()
                stroke(across(y, 2.4), f.line, 0.9)
            }
            glow(t(-6, 12), 8, rgb(0xFFFFFF, 0.4))
            stroke(down(mid), rgb(0xFFFFFF, 0.75), 1.5); stroke(down(mid), f.line, 0.5)
        case .tee:
            for y in [14.0, 9.5, 5, 0.5] { stroke(across(y, 2), f.line, 1.9) }
            glow(t(-6, 13), 8, rgb(0xFFFFFF, 0.35))
        case .floral:
            glow(t(-6, 13), 8, rgb(0xFFFFFF, 0.5))
            for (i, q) in [(-8.5, 12.0), (-3.5, 6.5), (4, 11.5), (8.5, 5), (-10, 2.5), (1.5, 0.5), (10.5, 13)].enumerated() {
                let c = t(q.0 + mid * 0.4, q.1)
                for k in 0..<5 { let a = Double(k) * 1.257 + Double(i); dot(c + Vec(x: cos(a) * 1.1, y: sin(a) * 1.1), 0.95, 0.95, [rgb(0xFFFFFF), rgb(0xF58FAE), rgb(0xFFFFFF)][i % 3]) }
                dot(c, 0.75, 0.75, rgb(0xF5B82E))
            }
        case .pajamas:
            for (x, y, r) in [(-8.0, 12.0, 1.5), (7, 9, 1.3), (-4, 3, 1.3), (9.5, 0.5, 1.5), (-10.5, 0, 1.1), (4.5, 15.5, 1)] { star(t(x + mid * 0.5, y), r * 1.5, rgb(0xFFE9A0)) }
            stroke(down(mid), f.line, 0.7)
            for y in [12.0, 6.5, 1] { dot(t(mid, y), 1.2, 1.2, rgb(0xFFF6DC)) }
        }
        ctx.restoreGState()
        // Collar or hood
        let neck = CGMutablePath()
        neck.move(to: t(-8.5, 20).cg); neck.addQuadCurve(to: t(8.5, 20).cg, control: t(e.pose.yaw * 2, 15.8).cg)
        switch kind {
        case .rain: stroke(neck, f.line, 6.4); stroke(neck, f.fill[0], 5.2)
        case .puffer: stroke(neck, f.line, 6.8); stroke(neck, f.fill[0], 5.6)
        case .tee: stroke(neck, f.line, 2.2)
        case .floral: stroke(neck, f.line, 4.4); stroke(neck, rgb(0xFFFFFF), 3.3)
        case .pajamas: stroke(neck, f.line, 4); stroke(neck, rgb(0xFFF6DC), 2.9)
        }
        if fading { ctx.endTransparencyLayer() }
        ctx.restoreGState()
    }

    private func star(_ c: Vec, _ r: Double, _ color: CGColor) {
        let p = CGMutablePath()
        for i in 0..<10 { let a = Double(i) * .pi / 5 + .pi / 2, q = i % 2 == 0 ? r : r * 0.45, v = CGPoint(x: c.x + cos(a) * q, y: c.y + sin(a) * q); if i == 0 { p.move(to: v) } else { p.addLine(to: v) } }
        p.closeSubpath(); ctx.addPath(p); ctx.setFillColor(color); ctx.fillPath()
    }

    /// On the nose, or pushed up on the forehead when they look somebody in the eye
    func sunglasses(_ e: Elf) {
        guard e.outfit.shades, e.dressed > 0.01 else { return }
        ctx.saveGState(); ctx.setAlpha(e.dressed)
        let v = mix(10.5, -2.6, e.pose.shade)
        func on(_ a: Double, _ y: Double) -> Vec { e.head(Vec(x: 19.5 * sin(a + e.faceTheta * 0.62), y: y + e.pose.pitch * 1.3)) }
        let frame = [rgb(0x2B2F3A), rgb(0xC9404F), rgb(0xE8E4DA), rgb(0x8A5A2C)][C.species.hashIndex % 4]
        let bar = CGMutablePath()
        bar.move(to: on(-1.25, v + 1.6).cg); bar.addQuadCurve(to: on(-0.4, v + 1.6).cg, control: on(-0.85, v + 2).cg)
        bar.move(to: on(-0.2, v + 1.2).cg); bar.addQuadCurve(to: on(0.2, v + 1.2).cg, control: on(0, v + 2.8).cg)
        bar.move(to: on(0.4, v + 1.6).cg); bar.addQuadCurve(to: on(1.25, v + 1.6).cg, control: on(0.85, v + 2).cg)
        stroke(bar, frame, 1.5)
        for s in [-1.0, 1.0] {
            let c = on(s * 0.42, v), w = 6 * max(0.6, cos(s * 0.42 + e.faceTheta * 0.62) + 0.05)
            let r = CGRect(x: c.x - w, y: c.y - 4.9, width: w * 2, height: 9.4), p = CGPath(roundedRect: r, cornerWidth: w * 0.75, cornerHeight: 4.2, transform: nil)
            fill(p, [rgb(0x25304A, 0.96), rgb(0x6E5B8C, 0.9)], from: c + Vec(x: 0, y: 5), to: c + Vec(x: 0, y: -5), line: frame, width: 1.3)
            let g = CGMutablePath()
            g.move(to: CGPoint(x: c.x - w * 0.5, y: c.y - 0.5)); g.addLine(to: CGPoint(x: c.x - w * 0.05, y: c.y + 3))
            stroke(g, rgb(0xFFFFFF, 0.65), 1.2)
        }
        ctx.restoreGState()
    }

    /// Cherry blossom behind the ear
    func blossom(_ e: Elf) {
        guard e.outfit.flower, e.dressed > 0.01 else { return }
        let c = e.head(Vec(x: 14.5 - e.face * 2, y: 12)), a0 = 0.3 + e.pose.headTilt
        ctx.saveGState(); ctx.setAlpha(e.dressed)
        for (o, r) in [(Vec(x: 5, y: -4.5), 0.62), (Vec(), 1.0)] {
            let m = c + o
            for i in 0..<5 {
                let a = a0 + Double(i) * 2 * .pi / 5, q = m + Vec(x: cos(a) * 3.3 * r, y: sin(a) * 3.3 * r)
                dot(q, 2.9 * r, 2.9 * r, rgb(0xC9627F, 0.55)); dot(q, 2.5 * r, 2.5 * r, rgb(0xFFC9D8)); dot(mix(m, q, 0.55), 1.3 * r, 1.3 * r, rgb(0xF58FAE, 0.55))
            }
            dot(m, 1.4 * r, 1.4 * r, rgb(0xFFE08A))
        }
        ctx.restoreGState()
    }

    /// Garland of fresh flowers and leaves
    func wreath(_ e: Elf) {
        guard e.outfit.wreath, e.dressed > 0.01 else { return }
        ctx.saveGState(); ctx.setAlpha(e.dressed)
        let wide = C.species == .mushroom ? 26.0 : 20, colors: [(UInt32, UInt32)] = [(0xFFFFFF, 0xB9C4D6), (0xFFB3CB, 0xD96C92), (0xFFE27A, 0xD99A22), (0xCDB8FA, 0x8565C6)]
        func at(_ u: Double) -> Vec { e.head(Vec(x: u * wide, y: 8.2 + 4.4 * (1 - u * u) + e.face * u * 0.8)) }
        let band = CGMutablePath(); band.move(to: at(-1).cg); band.addQuadCurve(to: at(1).cg, control: e.head(Vec(x: e.face * 2, y: 17)).cg)
        stroke(band, rgb(0x3F7E35), 2.6); stroke(band, rgb(0x86C563), 1.4)
        for i in 0..<9 { // leaves
            let u = -0.95 + Double(i) * 0.2375, c = at(u), a = (i % 2 == 0 ? 0.9 : -0.7) + u
            ctx.saveGState(); ctx.translateBy(x: c.x, y: c.y); ctx.rotate(by: a)
            dot(Vec(x: 2.2, y: 0), 3.2, 1.6, rgb(0x3F8A3A)); dot(Vec(x: 2.2, y: 0), 2.7, 1.2, rgb(0x93D36C))
            ctx.restoreGState()
        }
        for i in 0..<5 {
            let u = -0.8 + Double(i) * 0.4 + e.face * 0.06, c = at(u), f = colors[(i + C.species.hashIndex) % colors.count], r = i == 2 ? 1.15 : 0.95
            for k in 0..<5 { let a = Double(k) * 1.257 + 0.3 + Double(i), q = c + Vec(x: cos(a) * 2.5 * r, y: sin(a) * 2.5 * r); dot(q, 2.15 * r, 2.15 * r, rgb(f.1, 0.8)); dot(q, 1.8 * r, 1.8 * r, rgb(f.0)) }
            dot(c, 1.5 * r, 1.5 * r, rgb(i % 2 == 0 ? 0xF5B82E : 0xFFF3B0))
        }
        ctx.restoreGState()
    }

    /// Watering can or dandelion
    func prop(_ e: Elf) {
        let k = e.propSize
        guard k > 0.02 else { return }
        let h = e.hand(e.frontArm), d: Double = e.pose.yaw >= 0 ? 1 : -1, a = e.actionTime
        ctx.saveGState(); ctx.translateBy(x: h.x, y: h.y); ctx.scaleBy(x: k * (e.action == .water ? d : 1), y: k)
        if e.action == .water {
            let pour = a > 0.7 && a < 3.3, tilt = -(pour ? 0.5 : 0.05) - 0.05 * sin(a * 3)
            ctx.rotate(by: tilt)
            func path(_ f: (CGMutablePath) -> Void) -> CGPath { let p = CGMutablePath(); f(p); return p }
            let line = rgb(0x1F5B78, 0.85), spout = path { $0.move(to: CGPoint(x: 9, y: -11)); $0.addQuadCurve(to: CGPoint(x: 21, y: -1), control: CGPoint(x: 15, y: -9)) }
            stroke(spout, line, 4.2); stroke(spout, rgb(0x6CC3DE), 2.9)
            let rose = path { $0.move(to: CGPoint(x: 19, y: 1)); $0.addLine(to: CGPoint(x: 23.5, y: -3)) }
            stroke(rose, line, 3.6); stroke(rose, rgb(0x9ADDF0), 2.3)
            let handle = path { $0.move(to: CGPoint(x: -3, y: -3.5)); $0.addCurve(to: CGPoint(x: 9, y: -3.5), control1: CGPoint(x: -4, y: 4), control2: CGPoint(x: 10, y: 4)) }
            stroke(handle, line, 2.9); stroke(handle, rgb(0x6CC3DE), 1.7)
            let pot = path { $0.addRoundedRect(in: CGRect(x: -4.5, y: -15, width: 15, height: 12.5), cornerWidth: 2.6, cornerHeight: 2.6) }
            fill(pot, [rgb(0xA6E4F5), rgb(0x3F9DC2)], from: Vec(x: -3, y: -3), to: Vec(x: 9, y: -15), line: line)
            dot(Vec(x: 3, y: -9), 1.5, 1.5, rgb(0xFFF4B8)); for q in 0..<5 { let v = Double(q) * 1.257; dot(Vec(x: 3 + cos(v) * 2.4, y: -9 + sin(v) * 2.4), 1.35, 1.35, rgb(0xFFFFFF, 0.95)) }
            if pour {
                ctx.rotate(by: -tilt)
                let o = Vec(x: 20 * cos(tilt) + 1.5, y: 20 * sin(tilt) - 1)
                for q in 0..<12 { // thin arcs of water
                    let u = (a * 2.4 + Double(q) * 0.291).truncatingRemainder(dividingBy: 1), fan = Double(q % 4) * 1.9
                    dot(o + Vec(x: (4 + fan) * u, y: 2 * u - 21 * u * u), 0.8, 1.3, rgb(0x6FB6E8, 0.9 * (1 - u * 0.4)))
                }
            }
        } else {
            let stem = CGMutablePath(); stem.move(to: CGPoint(x: -0.5, y: -5)); stem.addQuadCurve(to: CGPoint(x: 0, y: 9), control: CGPoint(x: 1.5, y: 2))
            stroke(stem, rgb(0x3F7E35), 1.8); stroke(stem, rgb(0x93D36C), 0.9)
            let left = a < 1.4 ? 1.0 : a < 1.75 ? 0.5 : 0.12 // seeds still on it
            dot(Vec(x: 0, y: 10.5), 5.4 * left, 5.4 * left, rgb(0xF4F8FF, 0.5))
            for q in 0..<Int(24 * left) { let v = Double(q) * 2.4, l = q % 2 == 0 ? 5.6 : 3.7; dot(Vec(x: cos(v) * l, y: 10.5 + sin(v) * l), 1.2, 1.2, rgb(0xA9B6C8, 0.8)); dot(Vec(x: cos(v) * l, y: 10.5 + sin(v) * l), 0.95, 0.95, rgb(0xFFFFFF)) }
            dot(Vec(x: 0, y: 10.5), 1.3, 1.3, rgb(0x9A8A55))
        }
        ctx.restoreGState()
    }

    func lantern(_ e: Elf) {
        let k = e.pose.lamp * (e.outfit.lantern ? e.dressed : 0)
        guard k > 0.02 else { return }
        let h = e.hand(1) + Vec(x: 1, y: -1), a = sin(e.time * 2.1) * 0.07 - e.pose.lean * 0.2 + sin(e.phase * 2 * .pi) * 0.16 * e.pose.gait
        ctx.saveGState(); ctx.setAlpha(k)
        ctx.translateBy(x: h.x, y: h.y); ctx.rotate(by: a)
        let flame = 0.9 + 0.1 * sin(e.time * 7) * sin(e.time * 3.3)
        glow(Vec(x: 0, y: -10), 27 * flame, rgb(0xFFD27A, 0.5))
        let ring = CGMutablePath()
        ring.move(to: CGPoint(x: -3.4, y: -5)); ring.addQuadCurve(to: CGPoint(x: 3.4, y: -5), control: CGPoint(x: 0, y: 5))
        stroke(ring, rgb(0x4A3A2C), 1.2)
        let glass = CGPath(roundedRect: CGRect(x: -4.3, y: -15, width: 8.6, height: 9.4), cornerWidth: 2.4, cornerHeight: 2.4, transform: nil)
        fill(glass, [rgb(0xFFF6CE), rgb(0xFFC45A)], from: Vec(x: 0, y: -6), to: Vec(x: 0, y: -15), line: rgb(0x4A3A2C), width: 1)
        glow(Vec(x: 0, y: -11), 4, rgb(0xFFFFFF, 0.95))
        for y in [-16.6, -6.4] {
            let cap = CGPath(roundedRect: CGRect(x: -5, y: y, width: 10, height: 2.4), cornerWidth: 1, cornerHeight: 1, transform: nil)
            fill(cap, [rgb(0x8A6A48), rgb(0x54402C)], from: Vec(x: 0, y: y + 2), to: Vec(x: 0, y: y), line: rgb(0x33261A, 0.8), width: 0.5)
        }
        ctx.restoreGState()
    }
}
