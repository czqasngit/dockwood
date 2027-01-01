import AppKit

enum TreeKind: CaseIterable {
    case oak, birch, cherry, willow, fir, shrub
    var box: CGSize {
        switch self {
        case .oak: CGSize(width: 190, height: 186)
        case .birch: CGSize(width: 120, height: 190)
        case .cherry: CGSize(width: 190, height: 144)
        case .willow: CGSize(width: 180, height: 158)
        case .fir: CGSize(width: 130, height: 178)
        case .shrub: CGSize(width: 100, height: 64)
        }
    }
}

/// One particular tree: its trunk and branches never change, only what the season hangs on them.
/// Drawn at its final size, so that a small tree has fewer leaves rather than tiny ones.
final class TreeArt {
    let kind: TreeKind, size: Double
    private struct Limb { let a: CGPoint, c: CGPoint, b: CGPoint, wa: Double, wb: Double }
    private struct Puff { let at: CGPoint, r: Double, back: Bool }
    private struct Strand { let at: CGPoint, long: Double, bow: Double, back: Bool }
    private struct Tier { let y: Double, half: Double, rise: Double }
    private struct Dice: RandomNumberGenerator {
        var s: UInt64
        mutating func next() -> UInt64 { s &+= 0x9E3779B97F4A7C15; var z = s; z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9; z = (z ^ (z >> 27)) &* 0x94D049BB133111EB; return z ^ (z >> 31) }
    }
    private var dice: Dice
    private let seed: UInt64, scale: Double
    private var limbs: [Limb] = [], puffs: [Puff] = [], strands: [Strand] = [], tiers: [Tier] = []

    init(_ kind: TreeKind, size: Double, scale: Double = 2, seed: UInt64 = .random(in: 0...(.max))) {
        self.kind = kind; self.size = size; self.scale = scale; self.seed = seed; dice = Dice(s: seed)
        grow()
    }

    /// Top of the crown above the ground, and roughly how far it reaches to the sides
    var height: Double { Double(kind.box.height) * size * 0.9 }
    var reach: Double { Double(kind.box.width) * size * 0.4 }

    private func rnd(_ a: Double, _ b: Double) -> Double { .random(in: a...b, using: &dice) }

    // MARK: Growing the branches

    private func limb(_ a: CGPoint, _ angle: Double, _ l: Double, _ wa: Double, _ wb: Double, bend: Double? = nil) -> CGPoint {
        let b = CGPoint(x: a.x + cos(angle) * l, y: a.y + sin(angle) * l), k = (bend ?? rnd(-0.16, 0.16)) * l
        limbs.append(Limb(a: a, c: CGPoint(x: (a.x + b.x) / 2 - sin(angle) * k, y: (a.y + b.y) / 2 + cos(angle) * k), b: b, wa: wa, wb: wb))
        return b
    }

    private func fork(_ p: CGPoint, _ angle: Double, _ l: Double, _ w: Double, _ depth: Int, _ spread: Double, _ r: Double) {
        let e = limb(p, angle, l, w, w * 0.66)
        if depth > 0 { _ = limb(CGPoint(x: mix(p.x, e.x, 0.6), y: mix(p.y, e.y, 0.6)), angle + (rnd(0, 1) < 0.5 ? -0.8 : 0.8), l * 0.5, w * 0.3, 0.4) }
        if depth <= 1 { puffs.append(Puff(at: e, r: r * rnd(0.82, 1.18), back: rnd(0, 1) < 0.34)) }
        if depth == 0 { // fine twigs, seen when the leaves are gone
            puffs.append(Puff(at: CGPoint(x: e.x + cos(angle) * l * 0.6, y: e.y + sin(angle) * l * 0.6), r: r * rnd(0.7, 0.85), back: false))
            for s in [-1.0, -0.3, 0.35, 1] {
                let a = angle + s * rnd(0.35, 0.65), q = limb(e, a, l * rnd(0.4, 0.65), w * 0.45, 0.6)
                for z in [-0.45, 0.4] { _ = limb(q, a + z * rnd(0.7, 1.3), l * rnd(0.22, 0.4), 0.7, 0.3) }
            }
            return
        }
        for s in [-1.0, 1] { fork(e, mix(angle + s * spread * rnd(0.6, 1.1), .pi / 2, 0.1), l * rnd(0.72, 0.9), w * 0.66, depth - 1, spread, r) }
    }

    private func grow() {
        let o = CGPoint.zero, up = Double.pi / 2
        switch kind {
        case .oak:
            let t = limb(o, up + rnd(-0.08, 0.08), rnd(36, 48), 13, 9)
            for a in [-0.86, 0.02, 0.82] { fork(t, up + a + rnd(-0.1, 0.1), abs(a) < 0.1 ? rnd(30, 34) : rnd(25, 29), 7, 2, abs(a) < 0.1 ? 0.42 : 0.54, 18) }
            for x in [-30.0, 0, 31] { puffs.append(Puff(at: CGPoint(x: t.x + x, y: t.y + 24 + rnd(-3, 6) - abs(x) * 0.15), r: 15, back: false)) }
            puffs.append(Puff(at: CGPoint(x: t.x, y: t.y + 48), r: 24, back: true))
        case .cherry:
            let t = limb(o, up + rnd(-0.2, 0.2), rnd(24, 32), 11, 8)
            for a in [-0.98, -0.1, 0.92] { fork(t, up + a + rnd(-0.14, 0.14), rnd(21, 27), 6, 2, 0.56, 14.5) }
            puffs.append(Puff(at: CGPoint(x: t.x, y: t.y + 32), r: 19, back: true))
        case .birch:
            var p = o, w = 7.5
            for i in 0..<4 { let n = limb(p, up + rnd(-0.07, 0.07), i == 0 ? 44 : 36, w, w - 1.6); p = n; w -= 1.6 }
            var y = rnd(48, 54), side = rnd(0, 1) < 0.5 ? -1.0 : 1
            while y < 146 {
                let l = 31 - (y - 48) * 0.19, x = trunk(at: y), e = limb(CGPoint(x: x, y: y), up - side * rnd(0.55, 0.85), l, 2.6, 1.1)
                puffs.append(Puff(at: e, r: rnd(10, 13), back: rnd(0, 1) < 0.35)); puffs.append(Puff(at: CGPoint(x: (x + e.x) / 2, y: (y + e.y) / 2 + 4), r: rnd(8, 11), back: rnd(0, 1) < 0.5))
                for s in [-0.5, 0.4] { _ = limb(e, up - side * (0.5 + s), 10, 1, 0.4) }
                y += rnd(8, 12); side = -side
            }
            puffs.append(Puff(at: CGPoint(x: p.x, y: p.y + 4), r: 10, back: false))
        case .willow:
            let t = limb(o, up + rnd(-0.12, 0.12), rnd(38, 46), 13, 9)
            for a in [-1.02, -0.5, 0.05, 0.52, 1.0] {
                let m = limb(t, up + a * 0.72, rnd(38, 46), 6, 3.4, bend: -a * 0.2), e = limb(m, up + a * 1.7, rnd(20, 26), 3.4, 1.4, bend: -a * 0.25)
                for q in [m, CGPoint(x: (m.x + e.x) / 2, y: (m.y + e.y) / 2 + 2), e] { puffs.append(Puff(at: q, r: rnd(11, 15), back: rnd(0, 1) < 0.4)) }
                for i in 0...8 {
                    let f = Double(i) / 8, q = CGPoint(x: mix(mix(t.x, m.x, 0.55), e.x, f) + rnd(-4, 4), y: mix(m.y - 6, e.y, f) + rnd(-3, 5))
                    strands.append(Strand(at: q, long: min(q.y - 12, rnd(34, 74)), bow: rnd(-3, 3) + a * 5, back: rnd(0, 1) < 0.45))
                }
            }
        case .fir:
            _ = limb(o, up, 150, 9, 2, bend: 0)
            let n = 8
            for i in 0..<n { let f = Double(i) / Double(n - 1); tiers.append(Tier(y: 15 + 122 * pow(f, 0.94), half: mix(50, 11, pow(f, 0.9)) * rnd(0.92, 1.08), rise: mix(33, 24, f))) }
        case .shrub:
            for a in [-1.05, -0.55, -0.08, 0.45, 1.0] {
                let e = limb(CGPoint(x: a * 4, y: 0), up - a, rnd(17, 26), 2.8, 1.4)
                puffs.append(Puff(at: e, r: rnd(10.5, 14), back: rnd(0, 1) < 0.3))
                for s in [-0.4, 0.45] { let q = limb(e, up - a * 0.7 + s, rnd(9, 14), 1.4, 0.5); puffs.append(Puff(at: q, r: rnd(7, 9.5), back: rnd(0, 1) < 0.4)) }
            }
            puffs.append(Puff(at: CGPoint(x: 0, y: 13), r: 14, back: true))
        }
    }

    private func trunk(at y: Double) -> Double {
        for l in limbs.prefix(4) where y <= l.b.y { return mix(l.a.x, l.b.x, (y - l.a.y) / max(1, l.b.y - l.a.y)) }
        return limbs[3].b.x
    }

    // MARK: Painting

    private func image(_ body: (CGContext) -> Void) -> CGImage {
        let k = scale * size, b = kind.box
        let c = CGContext(data: nil, width: max(1, Int(b.width * k)), height: max(1, Int(b.height * k)), bitsPerComponent: 8, bytesPerRow: 0, space: Palette.space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.scaleBy(x: k, y: k); c.setLineCap(.round); c.setLineJoin(.round); c.translateBy(x: b.width / 2, y: 3)
        body(c)
        return c.makeImage()!
    }

    private func point(_ l: Limb, _ t: Double) -> CGPoint {
        let u = 1 - t
        return CGPoint(x: u * u * l.a.x + 2 * u * t * l.c.x + t * t * l.b.x, y: u * u * l.a.y + 2 * u * t * l.c.y + t * t * l.b.y)
    }
    private func normal(_ l: Limb, _ t: Double) -> CGPoint {
        let x = (1 - t) * (l.c.x - l.a.x) + t * (l.b.x - l.c.x), y = (1 - t) * (l.c.y - l.a.y) + t * (l.b.y - l.c.y), d = max(0.001, hypot(x, y))
        return CGPoint(x: -y / d, y: x / d)
    }
    private func outline(_ l: Limb, root: Bool, grow g: Double = 0) -> CGPath {
        let p = CGMutablePath(), n = 9
        func half(_ t: Double) -> Double { mix(l.wa, l.wb, t) / 2 + (root ? 5 * pow(max(0, 1 - t * 4.5), 2) : 0) + g }
        for i in 0...n { let t = Double(i) / Double(n), q = point(l, t), m = normal(l, t), h = half(t), e = CGPoint(x: q.x + m.x * h, y: q.y + m.y * h); i == 0 ? p.move(to: e) : p.addLine(to: e) }
        for i in (0...n).reversed() { let t = Double(i) / Double(n), q = point(l, t), m = normal(l, t), h = half(t); p.addLine(to: CGPoint(x: q.x - m.x * h, y: q.y - m.y * h)) }
        p.closeSubpath()
        return p
    }

    func wood() -> CGImage {
        dice = Dice(s: seed ^ 1)
        let (light, mid, dark, line): (UInt32, UInt32, UInt32, UInt32) = switch kind {
        case .birch: (0xFFFDF6, 0xEDE7DA, 0xB9B0A3, 0x6E655C)
        case .cherry: (0xB0796A, 0x84513F, 0x553024, 0x38201A)
        case .willow: (0xAE9B72, 0x85734E, 0x574A30, 0x3A3120)
        case .fir: (0xA97B55, 0x7B5437, 0x4C3222, 0x332116)
        default: (0xB48A64, 0x896043, 0x553926, 0x392519)
        }
        return image { c in
            for q in strands { // bare willow shoots
                c.move(to: q.at); c.addQuadCurve(to: CGPoint(x: q.at.x + q.bow * 0.95, y: q.at.y - q.long * 0.92), control: CGPoint(x: q.at.x + q.bow, y: q.at.y - q.long * 0.4))
                c.setStrokeColor(rgb(q.back ? 0x8A6E38 : 0xB08E4C)); c.setLineWidth(0.9); c.strokePath()
            }
            for (i, l) in limbs.enumerated() { c.addPath(outline(l, root: i == 0 && kind != .shrub, grow: l.wa > 3 ? 0.6 : 0.3)) }
            c.setFillColor(rgb(line, 0.9)); c.fillPath(using: .winding)
            for (i, l) in limbs.enumerated() { c.addPath(outline(l, root: i == 0 && kind != .shrub)); c.setFillColor(rgb(mid)); c.fillPath() }
            for (i, l) in limbs.enumerated() where l.wa > 2.2 {
                c.saveGState(); c.addPath(outline(l, root: i == 0 && kind != .shrub)); c.clip()
                // Lit from the upper left
                for (side, col, a) in [(0.34, light, 0.75), (-0.36, dark, 0.8)] as [(Double, UInt32, Double)] {
                    let flip = normal(l, 0.5).x > 0 ? -1.0 : 1
                    for s in 0...8 { let t = Double(s) / 8, q = point(l, t), m = normal(l, t), h = mix(l.wa, l.wb, t) * side * flip, e = CGPoint(x: q.x + m.x * h, y: q.y + m.y * h); s == 0 ? c.move(to: e) : c.addLine(to: e) }
                    c.setStrokeColor(rgb(col, a)); c.setLineWidth(max(l.wa * 0.3, 0.7)); c.strokePath()
                }
                if l.wa > 4.5 {
                    let long = hypot(l.b.x - l.a.x, l.b.y - l.a.y)
                    if kind == .birch { // the dark marks on white bark
                        var y = rnd(3, 7)
                        while y < long {
                            let q = point(l, y / long), w = l.wa * rnd(0.25, 0.6), x = q.x + rnd(-0.35, 0.35) * l.wa
                            c.move(to: CGPoint(x: x - w / 2, y: q.y)); c.addQuadCurve(to: CGPoint(x: x + w / 2, y: q.y), control: CGPoint(x: x, y: q.y + 1)); c.setStrokeColor(rgb(0x453C38, 0.85)); c.setLineWidth(rnd(0.6, 1.5)); c.strokePath()
                            y += rnd(4, 9)
                        }
                    } else { // grooves running along the trunk
                        for _ in 0..<Int(l.wa * 1.1) {
                            let t = rnd(0, 0.7), d = rnd(-0.4, 0.4) * l.wa, e = t + rnd(0.1, 0.3)
                            for s in 0...3 { let u = mix(t, e, Double(s) / 3), q = point(l, u), m = normal(l, u); let z = CGPoint(x: q.x + m.x * d, y: q.y + m.y * d); s == 0 ? c.move(to: z) : c.addLine(to: z) }
                            c.setStrokeColor(rgb(dark, 0.6)); c.setLineWidth(rnd(0.5, 0.9)); c.strokePath()
                        }
                        if kind == .oak, i == 0 { // a knothole
                            let q = point(l, 0.62)
                            c.setFillColor(rgb(line)); c.fillEllipse(in: CGRect(x: q.x - 2.2, y: q.y - 3, width: 4, height: 6)); c.setStrokeColor(rgb(light, 0.8)); c.setLineWidth(0.8); c.strokeEllipse(in: CGRect(x: q.x - 2.7, y: q.y - 3.5, width: 5, height: 7))
                        }
                    }
                }
                c.restoreGState()
            }
        }
    }

    /// Dark to light, how dense the crown is, and what grows between the leaves
    private struct Style { var ramp: [UInt32], dense = 1.0, bloom: Bloom? = nil, share = 0.0, wet = false }
    private enum Bloom { case blossom, pink, apple, berry, daisy, cone }

    private func style(_ w: Weather) -> Style? {
        let fir = kind == .fir
        switch w {
        case .snow:
            if fir { return Style(ramp: [0x12382F, 0x1F5143, 0x356F5C, 0x6A9C8B]) }
            return kind == .shrub ? Style(ramp: [0x1A4630, 0x2C6540, 0x468552, 0x7FB07A], bloom: .berry, share: 0.05) : nil
        case .spring:
            if fir { return Style(ramp: [0x1C5236, 0x35794A, 0x63A85A, 0xC2E77F]) }
            let green: [UInt32] = kind == .willow ? [0x5E9430, 0x8FC046, 0xBCDF66, 0xEAF8A4] : [0x3F7F36, 0x69AC47, 0x9BD161, 0xD9F293]
            return Style(ramp: green, dense: kind == .birch ? 0.75 : 0.85, bloom: kind == .cherry ? .pink : kind == .oak || kind == .shrub ? .blossom : nil, share: kind == .cherry ? 0.16 : 0.05)
        case .blossom:
            switch kind {
            case .cherry: return Style(ramp: [0xC8618A, 0xEC8FB1, 0xFFBFD3, 0xFFEDF3], dense: 1.05, bloom: .pink, share: 0.14)
            case .oak: return Style(ramp: [0xB78FB2, 0xDDB9D4, 0xF8E2EE, 0xFFFFFF], bloom: .pink, share: 0.05) // stands in for an old pear tree
            case .shrub: return Style(ramp: [0xA8326F, 0xD8549A, 0xF58ABB, 0xFFCDE2])
            case .fir: return Style(ramp: [0x1B4D38, 0x30704A, 0x569858, 0xA2CF78])
            default: return Style(ramp: [0x4C8B3C, 0x79B650, 0xA7D56C, 0xE0F4A0], dense: 0.85)
            }
        case .sunny:
            if fir { return Style(ramp: [0x164A33, 0x276842, 0x45904F, 0x8AC46B]) }
            return Style(ramp: [0x1F6430, 0x378E3A, 0x62B648, 0xB8E06C], dense: 1.1, bloom: kind == .cherry ? .apple : kind == .shrub ? .daisy : nil, share: kind == .cherry ? 0.022 : 0.04)
        case .rain, .storm:
            if fir { return Style(ramp: [0x0F3430, 0x1B4D42, 0x2F7059, 0x6FA58A], wet: true) }
            return Style(ramp: [0x164A3A, 0x28704F, 0x459665, 0x8BCB98], wet: true)
        case .wind:
            switch kind {
            case .oak: return Style(ramp: [0x8E3B14, 0xCB621D, 0xF09430, 0xFFD36C], dense: 0.8)
            case .birch: return Style(ramp: [0xA86C10, 0xDEA21E, 0xF8CC3E, 0xFFF09A], dense: 0.6)
            case .cherry: return Style(ramp: [0x7C1B21, 0xB8302B, 0xE3593B, 0xFFA066], dense: 0.72)
            case .willow: return Style(ramp: [0x857A20, 0xB2A631, 0xD8C94E, 0xF3E98E], dense: 0.7)
            case .shrub: return Style(ramp: [0x7B2A26, 0xAB3F38, 0xD6664A, 0xF6AC6C], dense: 0.85, bloom: .berry, share: 0.03)
            case .fir: return Style(ramp: [0x1B4530, 0x2F6340, 0x4F8450, 0x93AE66], bloom: .cone, share: 0)
            }
        case .fog: return Style(ramp: fir ? [0x3F5C58, 0x58776F, 0x7B978B, 0xABC0B2] : [0x55726C, 0x75938A, 0x98B1A3, 0xC7D7C6], dense: 0.9)
        case .starry: return Style(ramp: fir ? [0x173A4C, 0x28586A, 0x447F88, 0xA3D3D0] : [0x1C4A60, 0x316E83, 0x56999F, 0xB9E6D9])
        case .none: return Style(ramp: fir ? [0x184634, 0x296447, 0x478A57, 0x86B873] : [0x2A6636, 0x458C46, 0x70B159, 0xB2DA80], dense: 0.95)
        }
    }

    /// The crown in two parts, behind and in front of the branches. Nil when the tree is bare
    func leaves(_ w: Weather) -> (back: CGImage, front: CGImage)? {
        guard let s = style(w) else { return nil }
        dice = Dice(s: seed ^ 2)
        let shades = (0...14).map { i -> CGColor in
            let f = Double(i) / 14 * 3, n = min(2, Int(f)), t = f - Double(n)
            func part(_ sh: UInt32) -> UInt32 { UInt32(mix(Double(s.ramp[n] >> sh & 255), Double(s.ramp[n + 1] >> sh & 255), t)) << sh }
            return rgb(part(16) | part(8) | part(0))
        }
        func shade(_ f: Double) -> CGColor { shades[max(0, min(14, Int(f * 14.99)))] }
        func half(_ back: Bool) -> CGImage { image { c in
            if kind == .fir { if !back { needles(c, s, shade) } } else {
                if !strands.isEmpty, back { hang(c, s, shade, true) }
                crown(c, puffs.filter { $0.back == back }, s, shade, back)
                if !strands.isEmpty, !back { hang(c, s, shade, false) }
            }
            if !back, w != .snow { tuft(c, w) }
        } }
        return (half(true), half(false))
    }

    /// A leaf grows with the tree, but not as much: small trees would otherwise look like toys seen from far away
    private var leafSize: Double { 4.6 / pow(size, 0.55) }

    private func leaf(_ c: CGContext, _ p: CGPoint, _ angle: Double, _ l: Double, _ w: Double, _ col: CGColor) {
        let x = cos(angle) * l / 2, y = sin(angle) * l / 2, nx = -sin(angle) * w, ny = cos(angle) * w
        c.move(to: CGPoint(x: p.x - x, y: p.y - y)); c.addQuadCurve(to: CGPoint(x: p.x + x, y: p.y + y), control: CGPoint(x: p.x + nx, y: p.y + ny)); c.addQuadCurve(to: CGPoint(x: p.x - x, y: p.y - y), control: CGPoint(x: p.x - nx, y: p.y - ny))
        c.setFillColor(col); c.fillPath()
    }

    private func crown(_ c: CGContext, _ list: [Puff], _ s: Style, _ shade: (Double) -> CGColor, _ back: Bool) {
        guard !list.isEmpty else { return }
        let low = puffs.map(\.at.y).min()! - 14, high = puffs.map(\.at.y).max()! + 14, L = leafSize, blossoming = s.ramp[3] > 0xF00000 && kind != .birch && s.ramp[0] & 0xFF > 0x50
        for p in list.sorted(by: { $0.at.y > $1.at.y }) { // lower clusters overlap the ones above
            // Airy underside first, then leaves from the shaded rim to the lit top
            let n = Int(p.r * p.r * 1.5 / (L * L) * 4.2 * s.dense)
            var at: [(CGPoint, Double)] = []
            for i in 0..<n {
                let a = rnd(0, 2 * .pi), d = sqrt(rnd(0, 1)) * (i < n / 3 ? 1.08 : 0.94), q = CGPoint(x: p.at.x + cos(a) * d * p.r * 1.12, y: p.at.y + sin(a) * d * p.r * 0.92)
                let tall = (q.y - low) / (high - low)
                at.append((q, 0.36 + 0.3 * sin(a) * d - 0.16 * cos(a) * d + 0.3 * (tall - 0.5) + rnd(-0.12, 0.12) - (back ? 0.24 : 0) + (i < n / 3 ? -0.22 : 0.06)))
            }
            for (q, f) in at.prefix(n / 3) + at.dropFirst(n / 3).sorted(by: { $0.1 < $1.1 }) { leaf(c, q, rnd(0, .pi * 2), L * rnd(0.85, 1.35), L * (blossoming ? 0.62 : 0.46), shade(f)) }
            guard !back else { continue }
            if let b = s.bloom { for (q, f) in at where rnd(0, 1) < s.share && f > 0.18 { bloom(c, b, q) } }
            if s.wet { for (q, f) in at where f > 0.45 && rnd(0, 1) < 0.06 { c.setFillColor(rgb(0xF2FFFF, 0.9)); c.fillEllipse(in: CGRect(x: q.x, y: q.y, width: 1.3, height: 1.1)) } }
        }
    }

    private func bloom(_ c: CGContext, _ b: Bloom, _ q: CGPoint) {
        func dot(_ x: Double, _ y: Double, _ r: Double, _ col: CGColor) { c.setFillColor(col); c.fillEllipse(in: CGRect(x: q.x + x - r, y: q.y + y - r, width: r * 2, height: r * 2)) }
        let k = 1 / pow(size, 0.45)
        switch b {
        case .blossom, .pink, .daisy:
            let turn = rnd(0, 1.2), edge: UInt32 = b == .pink ? 0xD4668F : b == .daisy ? 0xB9C4D8 : 0xC9A7BE
            for i in 0..<5 { let a = Double(i) * 1.257 + turn; dot(cos(a) * 1.7 * k, sin(a) * 1.7 * k, 1.6 * k, rgb(edge, 0.6)) }
            for i in 0..<5 { let a = Double(i) * 1.257 + turn; dot(cos(a) * 1.7 * k, sin(a) * 1.7 * k, 1.3 * k, rgb(b == .pink ? 0xFFDCE8 : 0xFFFFFF)) }
            dot(0, 0, 0.9 * k, rgb(b == .pink ? 0xE0527F : 0xFFC93C))
        case .apple, .berry:
            let r = (b == .apple ? 3.1 : 1.7) * k
            dot(0, 0, r + 0.4, rgb(0x6E1420)); dot(0, 0, r, rgb(0xDB2F38)); dot(-r * 0.2, r * 0.2, r * 0.65, rgb(0xF4604F)); dot(-r * 0.35, r * 0.4, r * 0.25, rgb(0xFFFFFF, 0.85))
            if b == .apple { leaf(c, CGPoint(x: q.x + 1.6 * k, y: q.y + r + 0.8), 0.5, 4 * k, 1.5 * k, rgb(0x5FA53E)) }
        case .cone: break
        }
    }

    /// Willow: long thin shoots with narrow leaves
    private func hang(_ c: CGContext, _ s: Style, _ shade: (Double) -> CGColor, _ back: Bool) {
        let L = leafSize
        for q in strands where q.back == back {
            func at(_ t: Double) -> CGPoint { CGPoint(x: q.at.x + q.bow * sin(t * 1.9), y: q.at.y - q.long * t) }
            c.move(to: at(0)); for i in 1...6 { c.addLine(to: at(Double(i) / 6)) }
            c.setStrokeColor(shade(back ? 0.1 : 0.3)); c.setLineWidth(0.8); c.strokePath()
            var t = 0.0, side = 1.0
            while t <= 1 { leaf(c, at(t), -.pi / 2 + side * rnd(0.3, 0.6), L * 1.35 * (1 - 0.35 * t), L * 0.32, shade((back ? 0.22 : 0.55) - t * 0.12 + rnd(-0.14, 0.2))); t += L * 0.5 / s.dense / q.long; side = -side }
        }
    }

    /// Lower edge of a fir bough: drooping, with a tip at either end
    private func bough(_ t: Tier, _ x: Double) -> Double { t.y - 7 * pow(abs(x) / t.half, 2) + 2.5 * cos(x * 0.5 + t.y) * (1 - abs(x) / t.half * 0.5) }

    private func needles(_ c: CGContext, _ s: Style, _ shade: (Double) -> CGColor) {
        let L = leafSize * 1.25
        for (i, t) in tiers.enumerated() {
            let f = Double(i) / Double(tiers.count - 1)
            let p = CGMutablePath(); p.move(to: CGPoint(x: -t.half * 0.94, y: bough(t, -t.half * 0.94) + 1))
            for j in 1...12 { let x = mix(-t.half, t.half, Double(j) / 12) * 0.94; p.addLine(to: CGPoint(x: x, y: bough(t, x) + 1)) }
            p.addQuadCurve(to: CGPoint(x: 0, y: t.y + t.rise), control: CGPoint(x: t.half * 0.3, y: t.y + t.rise * 0.42)); p.addQuadCurve(to: CGPoint(x: -t.half * 0.94, y: bough(t, -t.half * 0.94) + 1), control: CGPoint(x: -t.half * 0.3, y: t.y + t.rise * 0.42)); p.closeSubpath()
            c.addPath(p); c.setFillColor(shade(0.06)); c.fillPath()
            let n = Int(t.half * t.rise / (L * L) * 7)
            var at: [(CGPoint, Double, Double)] = []
            for _ in 0..<n {
                let u = rnd(-1, 1), x = u * t.half * 0.96, low = bough(t, x), top = t.rise * pow(1 - abs(u), 1.5) + 1.5, v = pow(rnd(0, 1), 1.25)
                // Needles fan outwards and down from the stem; tips of the boughs catch the light
                at.append((CGPoint(x: x, y: low + top * v), atan2(-1.15 + v * 0.3, u * 1.9), 0.52 - 0.5 * v - 0.16 * u + 0.16 * f + rnd(-0.14, 0.16)))
            }
            for (q, a, g) in at.sorted(by: { $0.0.y > $1.0.y }) { leaf(c, q, a, L * rnd(1, 1.5), L * 0.26, shade(g)) }
            if s.wet { for (q, _, g) in at where g > 0.5 && rnd(0, 1) < 0.1 { c.setFillColor(rgb(0xF2FFFF, 0.9)); c.fillEllipse(in: CGRect(x: q.x, y: q.y, width: 1.3, height: 1.1)) } }
            if case .cone? = s.bloom, i < 6 { for x in [-0.55, 0.3] where rnd(0, 1) < 0.7 {
                let q = CGPoint(x: x * t.half, y: bough(t, x * t.half) - 1)
                c.setFillColor(rgb(0x5A341C)); c.fillEllipse(in: CGRect(x: q.x - 2.2, y: q.y - 7, width: 4.4, height: 8)); c.setStrokeColor(rgb(0xC08A52)); c.setLineWidth(0.7)
                for k in 0..<3 { c.move(to: CGPoint(x: q.x - 1.6, y: q.y - 1.5 - Double(k) * 1.8)); c.addLine(to: CGPoint(x: q.x + 1.6, y: q.y - 1.5 - Double(k) * 1.8)) }; c.strokePath()
            } }
        }
    }

    /// Grass around the foot of the trunk, so that it grows out of something
    private func tuft(_ c: CGContext, _ w: Weather) {
        let (a, b): (UInt32, UInt32) = switch w {
        case .wind: (0xB98F3A, 0xE6C56A)
        case .rain, .storm: (0x2C6B4B, 0x5FA877)
        case .starry: (0x1C465A, 0x4A8790)
        case .fog: (0x6C8A80, 0x9DB5A6)
        default: (0x4A9440, 0x9ED369)
        }
        let wide = kind == .shrub ? 15.0 : 13
        for i in 0..<20 { let x = rnd(-wide, wide), h = rnd(4, 9) * (1 - abs(x) / wide * 0.5) / pow(size, 0.3); leaf(c, CGPoint(x: x, y: h / 2 - 1), .pi / 2 - x * 0.05 + rnd(-0.25, 0.25), h, 1.1, rgb(i % 3 == 0 ? b : a)) }
    }

    /// Snow resting on top of branches and boughs
    func snow() -> CGImage {
        dice = Dice(s: seed ^ 3)
        let white = rgb(0xFCFEFF), blue = rgb(0xA9C2E2)
        return image { c in
            func heap(_ list: [(CGPoint, Double)]) { // shaded below, white on top
                for (q, r) in list { c.setFillColor(blue); c.fillEllipse(in: CGRect(x: q.x - r - 0.5, y: q.y - r * 0.72 - 0.9, width: r * 2 + 1, height: r * 1.44)) }
                for (q, r) in list { c.setFillColor(white); c.fillEllipse(in: CGRect(x: q.x - r, y: q.y - r * 0.62, width: r * 2, height: r * 1.36)) }
            }
            if kind == .fir {
                for t in tiers {
                    var list: [(CGPoint, Double)] = []
                    for j in 0...16 {
                        let u = Double(j) / 8 - 1, x = u * t.half * 0.9
                        guard rnd(0, 1) < 0.86 else { continue }
                        list.append((CGPoint(x: x, y: bough(t, x) + 3.5 + t.rise * 0.34 * pow(1 - abs(u), 1.3) + rnd(-0.8, 0.8)), rnd(2.4, 4.2) * (1.05 - 0.35 * abs(u)) * min(1, t.half / 24 + 0.35)))
                    }
                    heap(list)
                }
                heap([(CGPoint(x: 0, y: tiers.last!.y + tiers.last!.rise - 3), 2.6), (CGPoint(x: 0, y: tiers.last!.y + tiers.last!.rise), 1.7)])
                return
            }
            if kind == .shrub {
                for p in puffs.sorted(by: { $0.at.y > $1.at.y }) where !p.back { heap((0...5).map { let u = Double($0) / 2.5 - 1; return (CGPoint(x: p.at.x + u * p.r * 0.85, y: p.at.y + p.r * (0.9 - 0.62 * u * u)), rnd(2.2, 3.6)) }) }
                return
            }
            for shade in [true, false] {
                for (i, l) in limbs.enumerated() where !(i == 0) && abs(l.b.x - l.a.x) > abs(l.b.y - l.a.y) * 0.22 {
                    let flat = abs(l.b.x - l.a.x) / max(0.1, hypot(l.b.x - l.a.x, l.b.y - l.a.y)), w = min(3.4, 0.55 + l.wa * 0.42) * (0.45 + 0.55 * flat)
                    for s in 0...6 {
                        let t = mix(0.06, 0.97, Double(s) / 6), q = point(l, t), m = normal(l, t), up = m.y > 0 ? 1.0 : -1, h = mix(l.wa, l.wb, t) / 2 + w * (shade ? 0.1 : 0.34)
                        let e = CGPoint(x: q.x + m.x * up * h, y: q.y + m.y * up * h); s == 0 ? c.move(to: e) : c.addLine(to: e)
                    }
                    c.setStrokeColor(shade ? blue : white); c.setLineWidth(w); c.strokePath()
                }
            }
            heap(limbs.dropFirst().filter { $0.wa > 3 }.map { ($0.b, min(3.4, $0.wb * 0.75)) }.map { (CGPoint(x: $0.0.x, y: $0.0.y + $0.1 * 0.7), $0.1) })
        }
    }
}
