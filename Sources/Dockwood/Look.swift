import CoreGraphics
import Foundation

enum Species: String, CaseIterable {
    case elf, frost, fox, penguin, bunny, bear, deer, mushroom, dragon
    case rat, ox, tiger, snake, horse, goat, monkey, rooster, dog, pig // with the bunny and the dragon, the whole zodiac
    case worker // a visitor: comes to clear the snow and leaves again
    var hashIndex: Int { Self.allCases.firstIndex(of: self)! }
    static let residents: [Species] = allCases.filter { $0 != .worker }
    static let zodiac: [Species] = [.rat, .ox, .tiger, .bunny, .dragon, .snake, .horse, .goat, .monkey, .rooster, .dog, .pig]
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
        case .rat: "Little Mouse"
        case .ox: "Little Ox"
        case .tiger: "Little Tiger"
        case .snake: "Little Snake"
        case .horse: "Little Horse"
        case .goat: "Little Goat"
        case .monkey: "Little Monkey"
        case .rooster: "Little Rooster"
        case .dog: "Little Dog"
        case .pig: "Little Pig"
        case .worker: "Snow Worker"
        }
    }
    /// Has hair, pointed ears and fur-cuffed boots
    var isElfin: Bool { [.elf, .frost, .mushroom, .worker].contains(self) }
    /// Uses the spring chains for a tail, twin tails or long ears
    var hasTails: Bool { [.fox, .frost, .bunny, .dragon, .rat, .ox, .tiger, .snake, .horse, .monkey, .dog].contains(self) }
    /// Extra umbrella height for antlers, ears and big hats
    var headroom: Double { switch self { case .deer, .bunny: 12; case .mushroom: 15; case .rat, .ox, .horse, .rooster: 9; case .goat, .tiger, .pig: 5; default: 0 } }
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
        case .rat:
            skin = [rgb(0xD5D1E0), rgb(0xA29DB8)]; skinLine = rgb(0x5E5870, 0.6)
            tunic = [rgb(0xFFE08A), rgb(0xE8A93A)]; tunicShine = rgb(0xFFFFFF, 0.32); hatLine = rgb(0x8F5C08, 0.55)
            sleeve = rgb(0xF3C25C); sleeveLine = rgb(0x8F5C08, 0.7)
            hand = rgb(0xF7C6CC); handLine = rgb(0xB97A88)
            boot = [rgb(0xB8B2CC), rgb(0x837D9C)]; bootLine = rgb(0x4B4660, 0.6); leg = rgb(0xB4AEC6); legLine = rgb(0x5E5870, 0.65)
            scarf = [rgb(0xA9DDFB), rgb(0x5BA6DE)]; scarfLine = rgb(0x2B6594, 0.5); scarfMain = rgb(0x7CC1EE); scarfShine = rgb(0xFFFFFF, 0.6)
            leaf = [rgb(0xFFE08A), rgb(0xE8A93A)]; leafLine = rgb(0x8F5C08, 0.5)
            iris = rgb(0x6A5C9A); irisGlow = rgb(0xCFC4F5, 0.75); brow = rgb(0x5E5870, 0.7); blush = rgb(0xFF8276, 0.42)
        case .ox:
            skin = [rgb(0xA57C66), rgb(0x74523F)]; skinLine = rgb(0x3E281D, 0.6)
            tunic = [rgb(0x7FB0E2), rgb(0x3A68A6)]; tunicShine = rgb(0xFFFFFF, 0.32); hatLine = rgb(0x1E3F70, 0.55)
            sleeve = rgb(0x5A8AC6); sleeveLine = rgb(0x1E3F70, 0.7)
            hand = rgb(0x8A6350); handLine = rgb(0x4A3024)
            boot = [rgb(0x5A4034), rgb(0x33221B)]; bootLine = rgb(0x20140E, 0.6); leg = rgb(0x8E6853); legLine = rgb(0x3E281D, 0.65)
            scarf = [rgb(0xFFDB7A), rgb(0xE5A02E)]; scarfLine = rgb(0x93600F, 0.5); scarfMain = rgb(0xF2BA48); scarfShine = rgb(0xFFFFFF, 0.6)
            leaf = [rgb(0x9CC8F0), rgb(0x4C82BE)]; leafLine = rgb(0x1E3F70, 0.5)
            iris = rgb(0x5A3A28); irisGlow = rgb(0xE8BE9A, 0.75); brow = rgb(0x3E281D, 0.7); blush = rgb(0xFF8276, 0.42)
        case .tiger:
            skin = [rgb(0xFFC05C), rgb(0xF08F2A)]; skinLine = rgb(0x94500F, 0.6)
            tunic = [rgb(0x63C8A2), rgb(0x22836C)]; tunicShine = rgb(0xFFFFFF, 0.32); hatLine = rgb(0x11503F, 0.55)
            sleeve = rgb(0x42A386); sleeveLine = rgb(0x11503F, 0.7)
            hand = rgb(0xFFB64E); handLine = rgb(0x94500F)
            boot = [rgb(0xF7A640), rgb(0xC9701C)]; bootLine = rgb(0x7A400C, 0.6); leg = rgb(0xF7A640); legLine = rgb(0x94500F, 0.65)
            scarf = [rgb(0xF36A62), rgb(0xBF2C3C)]; scarfLine = rgb(0x751C2A, 0.5); scarfMain = rgb(0xDB4650); scarfShine = rgb(0xFFFFFF, 0.6)
            leaf = [rgb(0x8FE0B8), rgb(0x3A9C78)]; leafLine = rgb(0x11503F, 0.5)
            iris = rgb(0x9A7A1E); irisGlow = rgb(0xFFE89A, 0.75); brow = rgb(0x6B3A12, 0.7); blush = rgb(0xFF8276, 0.42)
        case .snake:
            skin = [rgb(0xCBE684), rgb(0x86B944)]; skinLine = rgb(0x4A7022, 0.6)
            tunic = [rgb(0xC2A8F5), rgb(0x7C5AC8)]; tunicShine = rgb(0xFFFFFF, 0.32); hatLine = rgb(0x432A80, 0.55)
            sleeve = rgb(0x9F80E0); sleeveLine = rgb(0x432A80, 0.7)
            hand = rgb(0xB2D668); handLine = rgb(0x5C8A2C)
            boot = [rgb(0xB2D668), rgb(0x7DA83E)]; bootLine = rgb(0x4A7022, 0.6); leg = rgb(0xB2D668); legLine = rgb(0x4A7022, 0.65)
            scarf = [rgb(0xFFD0E4), rgb(0xEE8FB8)]; scarfLine = rgb(0xA84E7C, 0.5); scarfMain = rgb(0xF6A6C8); scarfShine = rgb(0xFFFFFF, 0.6)
            leaf = [rgb(0xD6C2FA), rgb(0x8E6CD4)]; leafLine = rgb(0x432A80, 0.5)
            iris = rgb(0xB8841E); irisGlow = rgb(0xFFE58C, 0.75); brow = rgb(0x4A7022, 0.7); blush = rgb(0xFF8276, 0.42)
            belly = [rgb(0xFFF8D6), rgb(0xF0DFA0)]
        case .horse:
            skin = [rgb(0xC98458), rgb(0x94552F)]; skinLine = rgb(0x54290F, 0.6)
            tunic = [rgb(0x86D4DC), rgb(0x34929F)]; tunicShine = rgb(0xFFFFFF, 0.32); hatLine = rgb(0x155560, 0.55)
            sleeve = rgb(0x5BB4C0); sleeveLine = rgb(0x155560, 0.7)
            hand = rgb(0xB06F46); handLine = rgb(0x54290F)
            boot = [rgb(0x5A3A2C), rgb(0x32201A)]; bootLine = rgb(0x1E120E, 0.6); leg = rgb(0xBC784C); legLine = rgb(0x54290F, 0.65)
            scarf = [rgb(0xFFF6E2), rgb(0xE7D0A6)]; scarfLine = rgb(0x93723C, 0.5); scarfMain = rgb(0xF6E5C2); scarfShine = rgb(0xFFFFFF, 0.6)
            leaf = [rgb(0x9ADEE4), rgb(0x3E9CAA)]; leafLine = rgb(0x155560, 0.5)
            iris = rgb(0x5E3A1E); irisGlow = rgb(0xE9B988, 0.75); brow = rgb(0x3A2018, 0.7); blush = rgb(0xFF8276, 0.42)
            hair = [rgb(0x6A4232), rgb(0x3A221A)]; hairLine = rgb(0x22120C, 0.55); hairShine = rgb(0xB98468, 0.55)
        case .goat:
            skin = [rgb(0xFBE3CA), rgb(0xE3BD9A)]; skinLine = rgb(0x8E6844, 0.6)
            tunic = [rgb(0xA9D07A), rgb(0x608F40)]; tunicShine = rgb(0xFFFFFF, 0.32); hatLine = rgb(0x34561E, 0.55)
            sleeve = rgb(0x86B25C); sleeveLine = rgb(0x34561E, 0.7)
            hand = rgb(0xF3D6B8); handLine = rgb(0xA07850)
            boot = [rgb(0x8A6A4C), rgb(0x5A422E)]; bootLine = rgb(0x3A291A, 0.6); leg = rgb(0xFFF9EE); legLine = rgb(0xA99A80, 0.65)
            scarf = [rgb(0xF36A62), rgb(0xBF2C3C)]; scarfLine = rgb(0x751C2A, 0.5); scarfMain = rgb(0xDB4650); scarfShine = rgb(0xFFFFFF, 0.6)
            leaf = [rgb(0xC2E298), rgb(0x6FA04C)]; leafLine = rgb(0x34561E, 0.5)
            iris = rgb(0x8A7230); irisGlow = rgb(0xF2E0A0, 0.75); brow = rgb(0xA08A68, 0.7); blush = rgb(0xFF8276, 0.42)
        case .monkey:
            skin = [rgb(0xA8744C), rgb(0x744A2D)]; skinLine = rgb(0x432512, 0.6)
            tunic = [rgb(0xFFB45E), rgb(0xE2742E)]; tunicShine = rgb(0xFFFFFF, 0.32); hatLine = rgb(0x85400F, 0.55)
            sleeve = rgb(0xF2944A); sleeveLine = rgb(0x85400F, 0.7)
            hand = rgb(0xFBD2AE); handLine = rgb(0xA5714A)
            boot = [rgb(0x8A5A3A), rgb(0x56351F)]; bootLine = rgb(0x33190A, 0.6); leg = rgb(0x8E5E3C); legLine = rgb(0x432512, 0.65)
            scarf = [rgb(0xC3D98A), rgb(0x7FA04A)]; scarfLine = rgb(0x4C6626, 0.5); scarfMain = rgb(0xA3C068); scarfShine = rgb(0xFFFFFF, 0.6)
            leaf = [rgb(0xFFCB84), rgb(0xE88A3C)]; leafLine = rgb(0x85400F, 0.5)
            iris = rgb(0x6B4020); irisGlow = rgb(0xF0C08C, 0.75); brow = rgb(0x432512, 0.7); blush = rgb(0xFF8276, 0.42)
        case .rooster:
            skin = [rgb(0xFFFEF8), rgb(0xEBDCC0)]; skinLine = rgb(0x9A8258, 0.6)
            tunic = [rgb(0x8C9CF0), rgb(0x4755B8)]; tunicShine = rgb(0xFFFFFF, 0.32); hatLine = rgb(0x272F78, 0.55)
            sleeve = rgb(0x6A7ADA); sleeveLine = rgb(0x272F78, 0.7)
            hand = rgb(0xFFF8E8); handLine = rgb(0xA58E66)
            boot = [rgb(0xFFC15A), rgb(0xEE8A2C)]; bootLine = rgb(0x9A4F10, 0.6); leg = rgb(0xF6A03E); legLine = rgb(0x9A4F10, 0.65)
            scarf = [rgb(0xFFDB7A), rgb(0xE5A02E)]; scarfLine = rgb(0x93600F, 0.5); scarfMain = rgb(0xF2BA48); scarfShine = rgb(0xFFFFFF, 0.6)
            leaf = [rgb(0xFFA092), rgb(0xD8484C)]; leafLine = rgb(0x7E1C28, 0.5)
            iris = rgb(0x8A4A20); irisGlow = rgb(0xF5C88C, 0.75); brow = rgb(0x9A8258, 0.7); blush = rgb(0xFF8276, 0.42)
        case .dog:
            skin = [rgb(0xFFF8EC), rgb(0xECD2AE)]; skinLine = rgb(0x8E6A40, 0.6)
            tunic = [rgb(0xF78A76), rgb(0xC6454A)]; tunicShine = rgb(0xFFFFFF, 0.32); hatLine = rgb(0x78202A, 0.55)
            sleeve = rgb(0xDE645C); sleeveLine = rgb(0x78202A, 0.7)
            hand = rgb(0xFFF3E2); handLine = rgb(0xA07A4E)
            boot = [rgb(0xE5B98A), rgb(0xA8733F)]; bootLine = rgb(0x6B4420, 0.6); leg = rgb(0xF6E2C4); legLine = rgb(0x8E6A40, 0.65)
            scarf = [rgb(0xA9DDFB), rgb(0x5BA6DE)]; scarfLine = rgb(0x2B6594, 0.5); scarfMain = rgb(0x7CC1EE); scarfShine = rgb(0xFFFFFF, 0.6)
            leaf = [rgb(0xFFA694), rgb(0xD4504E)]; leafLine = rgb(0x78202A, 0.5)
            iris = rgb(0x5E3A1E); irisGlow = rgb(0xE9B988, 0.75); brow = rgb(0x7A5228, 0.7); blush = rgb(0xFF8276, 0.42)
        case .pig:
            skin = [rgb(0xFFD3D6), rgb(0xF5A0AE)]; skinLine = rgb(0xA8506A, 0.6)
            tunic = [rgb(0xB0E6CE), rgb(0x5AB498)]; tunicShine = rgb(0xFFFFFF, 0.32); hatLine = rgb(0x23705A, 0.55)
            sleeve = rgb(0x84CDB2); sleeveLine = rgb(0x23705A, 0.7)
            hand = rgb(0xFFC2CA); handLine = rgb(0xB45E76)
            boot = [rgb(0xE58A9C), rgb(0xB2566E)]; bootLine = rgb(0x7A2E46, 0.6); leg = rgb(0xF9B4C0); legLine = rgb(0xA8506A, 0.65)
            scarf = [rgb(0xFFDB7A), rgb(0xE5A02E)]; scarfLine = rgb(0x93600F, 0.5); scarfMain = rgb(0xF2BA48); scarfShine = rgb(0xFFFFFF, 0.6)
            leaf = [rgb(0xFFC6D0), rgb(0xEC7F98)]; leafLine = rgb(0xA03C5A, 0.5)
            iris = rgb(0x8A4058); irisGlow = rgb(0xFFC4D2, 0.75); brow = rgb(0xB45E76, 0.7); blush = rgb(0xFF8276, 0.42)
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
