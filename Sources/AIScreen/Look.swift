import CoreGraphics
import Foundation

enum Species: String, CaseIterable {
    case elf, frost, fox, penguin, bunny, bear, deer, mushroom, dragon
    case worker // a visitor: comes to clear the snow and leaves again
    var hashIndex: Int { Self.allCases.firstIndex(of: self)! }
    static let residents: [Species] = allCases.filter { $0 != .worker }
    var title: String {
        switch self {
        case .elf: "Green-Hat Elf"
        case .frost: "Frost Elf"
        case .fox: "Little Fox"
        case .penguin: "Little Penguin"
        case .bunny: "Snow Bunny"
        case .bear: "Little Bear"
        case .deer: "Little Reindeer"
        case .mushroom: "Mushroom Sprite"
        case .dragon: "Baby Dragon"
        case .worker: "Snow Worker"
        }
    }
    /// Has hair, pointed ears and fur-cuffed boots
    var isElfin: Bool { [.elf, .frost, .mushroom, .worker].contains(self) }
    /// Uses the spring chains for a tail, twin tails or long ears
    var hasTails: Bool { [.fox, .frost, .bunny, .dragon].contains(self) }
    /// Extra umbrella height for antlers, ears and big hats
    var headroom: Double { switch self { case .deer, .bunny: 12; case .mushroom: 15; default: 0 } }
    /// Wears something driven by the hat spring
    var hasHat: Bool { [.elf, .penguin, .mushroom].contains(self) }
}

/// Converts colours to the screen's colour space once, so drawing doesn't convert them every frame
enum Palette {
    static var space = CGColorSpace(name: CGColorSpace.sRGB)! { didSet { cache.removeAll(); gradients.removeAll() } }
    private static var cache: [UInt32: CGColor] = [:]
    private static var gradients: [[CGColor]: CGGradient] = [:]

    static func color(_ hex: UInt32, _ a: Double) -> CGColor {
        let base: CGColor
        if let c = cache[hex] { base = c } else {
            let s = CGColor(srgbRed: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255, alpha: 1)
            base = s.converted(to: space, intent: .defaultIntent, options: nil) ?? s
            cache[hex] = base
        }
        return a == 1 ? base : base.copy(alpha: a)!
    }

    static func gradient(_ c: [CGColor]) -> CGGradient {
        if let g = gradients[c] { return g }
        if gradients.count > 400 { gradients.removeAll() }
        let g = CGGradient(colorsSpace: space, colors: c as CFArray, locations: nil)!
        gradients[c] = g
        return g
    }
}

func rgb(_ hex: UInt32, _ a: Double = 1) -> CGColor { Palette.color(hex, a) }

/// Colours of one character
struct Look {
    let species: Species
    var skin = [rgb(0xFFEBDB), rgb(0xFBCBB0)], skinLine = rgb(0xC98468, 0.55)
    var hair = [rgb(0xF6C67A), rgb(0xCF8744)], hairLow = rgb(0xB87238), hairLine = rgb(0x9A5B28, 0.5), hairShine = rgb(0xFFE6B0, 0.65)
    var hat = [rgb(0x86CFA0), rgb(0x2F8C73)], hatLine = rgb(0x1C5E50, 0.55)
    var tunic = [rgb(0x74C396), rgb(0x2A8069)], tunicShine = rgb(0xE6FFD8, 0.32)
    var sleeve = rgb(0x46A07E), sleeveLine = rgb(0x1C5E50, 0.75)
    var hand = rgb(0xFFDDC8), handLine = rgb(0xD99A7D)
    let cuff = [rgb(0xFFF9EC), rgb(0xE9DCC3)]
    var boot = [rgb(0xB9794F), rgb(0x74432B)], bootLine = rgb(0x4B2918, 0.5)
    var leg = rgb(0xF3E7D3), legLine = rgb(0xB9A27F, 0.6)
    var scarf = [rgb(0xFF8E7E), rgb(0xD9485A)], scarfLine = rgb(0x992B40, 0.5), scarfMain = rgb(0xE9596A), scarfShine = rgb(0xFFA79A, 0.8)
    var leaf = [rgb(0xB8E07C), rgb(0x4FA057)], leafLine = rgb(0x2F6B3A, 0.55)
    var iris = rgb(0x3F8B78), irisGlow = rgb(0x9FF0CF, 0.75), brow = rgb(0xA8683A, 0.8), blush = rgb(0xFF8A7A, 0.5)

    var belly = [rgb(0xFFFFFF), rgb(0xD9E4F5)], wing = [rgb(0xFFC27A), rgb(0xF0793E)], wingLine = rgb(0x9C4316, 0.55)

    init(_ s: Species) {
        species = s
        switch s {
        case .elf: break
        case .frost:
            skin = [rgb(0xFFF1EA), rgb(0xF8D3CB)]; skinLine = rgb(0xB98797, 0.5)
            hair = [rgb(0xEAF3FF), rgb(0xA9BCEB)]; hairLow = rgb(0x8FA2DA); hairLine = rgb(0x6877B5, 0.5); hairShine = rgb(0xFFFFFF, 0.8)
            tunic = [rgb(0xB9C8FF), rgb(0x7280D6)]; tunicShine = rgb(0xFFFFFF, 0.35); hatLine = rgb(0x4B55A0, 0.55)
            sleeve = rgb(0x98A6F0); sleeveLine = rgb(0x4B55A0, 0.7)
            boot = [rgb(0xF3F1FF), rgb(0xB4B4E4)]; bootLine = rgb(0x6A6AAE, 0.6); leg = rgb(0x8F98DC); legLine = rgb(0x4B55A0, 0.6)
            scarf = [rgb(0xFFD0E4), rgb(0xEE8FB8)]; scarfLine = rgb(0xA84E7C, 0.5); scarfMain = rgb(0xF6A6C8); scarfShine = rgb(0xFFE4F0, 0.85)
            leaf = [rgb(0xFFD6E8), rgb(0xE58DB9)]; leafLine = rgb(0xA84E7C, 0.5)
            iris = rgb(0x5A86E0); irisGlow = rgb(0xB9DCFF, 0.8); brow = rgb(0x8492CC, 0.85); blush = rgb(0xFF8FA8, 0.5)
        case .fox:
            skin = [rgb(0xFFB066), rgb(0xEE7F35)]; skinLine = rgb(0x9C4715, 0.55)
            tunic = [rgb(0x78B4E8), rgb(0x2F62A8)]; tunicShine = rgb(0xE4F4FF, 0.32); hatLine = rgb(0x1E4275, 0.55)
            sleeve = rgb(0x4C86C8); sleeveLine = rgb(0x1E4275, 0.7)
            hand = rgb(0x6A4033); handLine = rgb(0x3C211A)
            boot = [rgb(0x7A4B3B), rgb(0x4A2B22)]; leg = rgb(0x6A4033); legLine = rgb(0x3C211A, 0.7)
            scarf = [rgb(0xFFDB7A), rgb(0xE5A02E)]; scarfLine = rgb(0x93600F, 0.5); scarfMain = rgb(0xF2BA48); scarfShine = rgb(0xFFEDB4, 0.85)
            leaf = [rgb(0xFFC36B), rgb(0xDE6B33)]; leafLine = rgb(0x8E3C16, 0.5)
            iris = rgb(0xB06A22); irisGlow = rgb(0xFFD98A, 0.8); brow = rgb(0x9C4715, 0.7); blush = rgb(0xFF6F5E, 0.32)
        case .penguin:
            skin = [rgb(0x566B9E), rgb(0x2B3A66)]; skinLine = rgb(0x17213F, 0.6)
            hat = [rgb(0xFF8F7C), rgb(0xCF3F50)]; hatLine = rgb(0x8A2334, 0.5)
            tunic = skin; tunicShine = rgb(0xB9CBFF, 0.25)
            boot = [rgb(0xFFC15A), rgb(0xEE8A2C)]; bootLine = rgb(0x9A4F10, 0.55); leg = rgb(0xF6A03E); legLine = rgb(0x9A4F10, 0.5)
            scarf = [rgb(0x8BE3D4), rgb(0x2F9F98)]; scarfLine = rgb(0x17625F, 0.5); scarfMain = rgb(0x4DBDB2); scarfShine = rgb(0xCBFAF0, 0.8)
            leaf = [rgb(0xA8E4F5), rgb(0x4B9FD0)]; leafLine = rgb(0x235F88, 0.5)
            iris = rgb(0x4B6CB0); irisGlow = rgb(0xBFD6FF, 0.7); brow = rgb(0x2B3A66, 0.55)
        case .bunny:
            skin = [rgb(0xFFFFFF), rgb(0xE2DFEE)]; skinLine = rgb(0x8C87A8, 0.6)
            tunic = [rgb(0xFFB9CB), rgb(0xE8708F)]; tunicShine = rgb(0xFFF2F6, 0.4); hatLine = rgb(0x9C3E5C, 0.5)
            sleeve = rgb(0xF592AD); sleeveLine = rgb(0x9C3E5C, 0.6)
            hand = rgb(0xFFFFFF); handLine = rgb(0x9A95B4)
            boot = [rgb(0xFFFFFF), rgb(0xD8D4E6)]; bootLine = rgb(0x8C87A8, 0.7); leg = rgb(0xF4F2FA); legLine = rgb(0x8C87A8, 0.6)
            scarf = [rgb(0xA9DDFB), rgb(0x5BA6DE)]; scarfLine = rgb(0x2B6594, 0.5); scarfMain = rgb(0x7CC1EE); scarfShine = rgb(0xE2F5FF, 0.85)
            leaf = [rgb(0xFFD0DC), rgb(0xEF7F9F)]; leafLine = rgb(0x9C3E5C, 0.5)
            iris = rgb(0xC2486B); irisGlow = rgb(0xFFC0D0, 0.8); brow = rgb(0xA29DBB, 0.7); blush = rgb(0xFF8FA8, 0.55)
        case .bear:
            skin = [rgb(0xC98F5E), rgb(0x99613A)]; skinLine = rgb(0x5A3319, 0.6)
            tunic = [rgb(0xF2705F), rgb(0xB92F3E)]; tunicShine = rgb(0xFFE0D8, 0.32); hatLine = rgb(0x751C2A, 0.55)
            sleeve = rgb(0xD94E50); sleeveLine = rgb(0x751C2A, 0.7)
            hand = rgb(0xB67B4C); handLine = rgb(0x5A3319)
            boot = [rgb(0xB67B4C), rgb(0x7D4B2A)]; bootLine = rgb(0x4A2912, 0.6); leg = rgb(0xAE7446); legLine = rgb(0x5A3319, 0.7)
            scarf = [rgb(0xFFF6E2), rgb(0xE7D0A6)]; scarfLine = rgb(0x93723C, 0.5); scarfMain = rgb(0xF6E5C2); scarfShine = rgb(0xFFFFFF, 0.8)
            leaf = [rgb(0xFF9A86), rgb(0xCB4048)]; leafLine = rgb(0x751C2A, 0.5)
            iris = rgb(0x7A4A25); irisGlow = rgb(0xF3C48A, 0.7); brow = rgb(0x5A3319, 0.75); blush = rgb(0xFF7A66, 0.38)
        case .deer:
            skin = [rgb(0xE3AE79), rgb(0xBF7F4C)]; skinLine = rgb(0x73431F, 0.55)
            tunic = [rgb(0xFFF7E8), rgb(0xDCC7A2)]; tunicShine = rgb(0xFFFFFF, 0.5); hatLine = rgb(0x8A6B3D, 0.55)
            sleeve = rgb(0xF0E1C4); sleeveLine = rgb(0x8A6B3D, 0.65)
            hand = rgb(0x6B4128); handLine = rgb(0x3E2413)
            boot = [rgb(0x7C4E32), rgb(0x4B2C1A)]; leg = rgb(0xCB8D5A); legLine = rgb(0x73431F, 0.65)
            scarf = [rgb(0xF36A62), rgb(0xBF2C3C)]; scarfLine = rgb(0x751C2A, 0.55); scarfMain = rgb(0xDB4650); scarfShine = rgb(0xFFB3A8, 0.8)
            leaf = [rgb(0x9AD08A), rgb(0x3E8757)]; leafLine = rgb(0x205234, 0.5)
            iris = rgb(0x6B4226); irisGlow = rgb(0xEFC08C, 0.75); brow = rgb(0x73431F, 0.7); blush = rgb(0xFF7F6C, 0.4)
        case .mushroom:
            hair = [rgb(0xB9805A), rgb(0x7E4D33)]; hairLow = rgb(0x683C27); hairLine = rgb(0x4A2817, 0.5); hairShine = rgb(0xE8BC94, 0.6)
            hat = [rgb(0xF7685C), rgb(0xC22A3C)]; hatLine = rgb(0x7A1626, 0.55)
            tunic = [rgb(0xFFF3DC), rgb(0xE0BF92)]; tunicShine = rgb(0xFFFFFF, 0.45)
            sleeve = rgb(0xF3DDB8); sleeveLine = rgb(0x9A7443, 0.6)
            boot = [rgb(0xD8574F), rgb(0x9A2936)]; bootLine = rgb(0x5E1520, 0.55)
            scarf = [rgb(0xC3D98A), rgb(0x7FA04A)]; scarfLine = rgb(0x4C6626, 0.5); scarfMain = rgb(0xA3C068); scarfShine = rgb(0xEDF8C8, 0.8)
            leaf = [rgb(0xFF8A7C), rgb(0xCC3546)]; leafLine = rgb(0x7A1626, 0.5)
            iris = rgb(0x7A9440); irisGlow = rgb(0xDDF0A0, 0.75); brow = rgb(0x683C27, 0.75)
        case .worker:
            hair = [rgb(0x8A5A3C), rgb(0x573320)]; hairLow = rgb(0x4A2B1A); hairLine = rgb(0x331C10, 0.5); hairShine = rgb(0xC99A74, 0.55)
            hat = [rgb(0xFFE06A), rgb(0xF0A81E)]; hatLine = rgb(0x8F5C08, 0.6)
            tunic = [rgb(0xFFA24A), rgb(0xEC6A1C)]; tunicShine = rgb(0xFFF0D8, 0.3)
            sleeve = rgb(0x4D6A9A); sleeveLine = rgb(0x24375A, 0.7)
            hand = rgb(0x5A5F6B); handLine = rgb(0x2E323B)
            boot = [rgb(0x5C6270), rgb(0x343944)]; bootLine = rgb(0x1E222A, 0.6); leg = rgb(0x4D6A9A); legLine = rgb(0x24375A, 0.7)
            scarf = [rgb(0x8FD0F0), rgb(0x3E8FC4)]; scarfLine = rgb(0x1F5B85, 0.5); scarfMain = rgb(0x5FAEDC); scarfShine = rgb(0xD8F2FF, 0.8)
            iris = rgb(0x4A6E9E); irisGlow = rgb(0xBFDCFF, 0.75); brow = rgb(0x573320, 0.8)
        case .dragon:
            skin = [rgb(0x86E2C8), rgb(0x33A896)]; skinLine = rgb(0x12594F, 0.6)
            tunic = skin; tunicShine = rgb(0xE9FFF6, 0.35); hatLine = rgb(0x12594F, 0.55)
            sleeve = rgb(0x5CC7B0); sleeveLine = rgb(0x12594F, 0.65)
            hand = rgb(0x6FD3BC); handLine = rgb(0x1C7467)
            boot = [rgb(0x7ADBC2), rgb(0x2F9C8B)]; bootLine = rgb(0x12594F, 0.6); leg = rgb(0x55C0AA); legLine = rgb(0x12594F, 0.6)
            belly = [rgb(0xFFF6D8), rgb(0xF3DBA2)]
            scarf = [rgb(0xC7A6F5), rgb(0x8659CF)]; scarfLine = rgb(0x4B2A8A, 0.5); scarfMain = rgb(0xA57DE4); scarfShine = rgb(0xEBDCFF, 0.8)
            leaf = [rgb(0xFFD08A), rgb(0xEE8142)]; leafLine = rgb(0x9C4316, 0.5)
            iris = rgb(0xC97A1E); irisGlow = rgb(0xFFE08C, 0.85); brow = rgb(0x12594F, 0.55); blush = rgb(0xFF8F7A, 0.45)
        }
    }
}
