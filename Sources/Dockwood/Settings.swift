import Foundation

enum Weather: String, CaseIterable {
    case spring, snow, rain, storm, wind, blossom, fog, sunny, starry, none
    var title: String {
        switch self {
        case .spring: "Spring"
        case .snow: "Snow"
        case .rain: "Rain"
        case .storm: "Thunderstorm"
        case .wind: "Windy Autumn"
        case .blossom: "Cherry Blossom"
        case .fog: "Fog"
        case .sunny: "Sunny"
        case .starry: "Starry Night"
        case .none: "None"
        }
    }
    var symbol: String {
        switch self {
        case .spring: "leaf"
        case .snow: "cloud.snow"
        case .rain: "cloud.rain"
        case .storm: "cloud.bolt.rain"
        case .wind: "wind"
        case .blossom: "camera.macro"
        case .fog: "cloud.fog"
        case .sunny: "sun.max"
        case .starry: "moon.stars"
        case .none: "cloud"
        }
    }
    var isWet: Bool { self == .rain || self == .storm }
    /// Something worth catching with an outstretched hand
    var hasCatch: Bool { [.snow, .wind, .blossom, .spring].contains(self) }
    /// Falling particles, relative to snow
    var amount: Double {
        switch self {
        case .snow, .rain: 1
        case .storm: 1.4
        case .wind: 0.3
        case .blossom: 0.45
        case .spring: 0.16
        case .fog, .sunny, .starry, .none: 0
        }
    }
}

enum Density: String, CaseIterable {
    case light, medium, heavy
    var title: String { ["light": "Light", "medium": "Medium", "heavy": "Heavy"][rawValue]! }
    var count: Int { switch self { case .light: 90; case .medium: 160; case .heavy: 260 } }
    var fireworks: Double { switch self { case .light: 0.36; case .medium: 0.5; case .heavy: 0.8 } }
    var alpha: Double { switch self { case .light: 0.5; case .medium: 0.7; case .heavy: 0.9 } }
}

/// How deep the snow on the Dock may get
enum SnowDepth: String, CaseIterable {
    case thin, medium, thick, deep
    var title: String { rawValue.capitalized }
    var scale: Double { switch self { case .thin: 0.55; case .medium: 1; case .thick: 1.7; case .deep: 2.5 } }
}

/// How many trees stand on the Dock and on windows
enum Trees: String, CaseIterable {
    case off, few, many
    var title: String { switch self { case .off: "No Trees"; case .few: "A Few Trees"; case .many: "Many Trees" } }
}

enum Settings {
    private static let d = UserDefaults.standard
    static var weather: Weather {
        get { Weather(rawValue: d.string(forKey: "weather") ?? "") ?? .snow }
        set { d.set(newValue.rawValue, forKey: "weather") }
    }
    /// Minutes between automatic weather changes, 0 = never
    static var weatherMinutes: Int {
        get { d.object(forKey: "weatherMinutes") == nil ? 5 : max(0, d.integer(forKey: "weatherMinutes")) }
        set { d.set(newValue, forKey: "weatherMinutes") }
    }
    static var density: Density {
        get { Density(rawValue: d.string(forKey: "density") ?? "") ?? .light }
        set { d.set(newValue.rawValue, forKey: "density") }
    }
    static var snowDepth: SnowDepth {
        get { SnowDepth(rawValue: d.string(forKey: "snowDepth") ?? "") ?? .medium }
        set { d.set(newValue.rawValue, forKey: "snowDepth") }
    }
    static var trees: Trees {
        get { Trees(rawValue: d.string(forKey: "trees") ?? "") ?? .few }
        set { d.set(newValue.rawValue, forKey: "trees") }
    }
    /// true: rain and snow in front of all windows; false: only on the desktop wallpaper
    static var inFront: Bool {
        get { d.object(forKey: "inFront") as? Bool ?? true }
        set { d.set(newValue, forKey: "inFront") }
    }
    /// Off by default: the user opts in from the menu
    static var onLockScreen: Bool {
        get { d.bool(forKey: "onLockScreen") }
        set { d.set(newValue, forKey: "onLockScreen") }
    }
    /// Snow, water and leaves also gather on window tops
    static var onWindows: Bool {
        get { d.object(forKey: "onWindows") as? Bool ?? true }
        set { d.set(newValue, forKey: "onWindows") }
    }
    /// Characters travel to windows and back
    static var visits: Bool {
        get { d.object(forKey: "visits") as? Bool ?? true }
        set { d.set(newValue, forKey: "visits") }
    }
    static var workerVisits: Bool {
        get { d.object(forKey: "workerVisits") as? Bool ?? true }
        set { d.set(newValue, forKey: "workerVisits") }
    }
    static var pets: [PetKind] {
        get {
            guard let names = d.stringArray(forKey: "pets") else { return PetKind.allCases }
            return PetKind.allCases.filter { names.contains($0.rawValue) }
        }
        set { d.set(newValue.map(\.rawValue), forKey: "pets") }
    }
    /// Everybody is invited unless the user says otherwise, so new characters turn up by themselves
    static var cast: [Species] {
        get {
            var out = d.stringArray(forKey: "uninvited") ?? []
            if d.object(forKey: "uninvited") == nil, let old = d.stringArray(forKey: "cast") { // before there was a zodiac
                out = ["elf", "frost", "fox", "penguin", "bunny", "bear", "deer", "mushroom", "dragon"].filter { !old.contains($0) }
            }
            return Species.residents.filter { !out.contains($0.rawValue) }
        }
        set { d.set(Species.residents.filter { !newValue.contains($0) }.map(\.rawValue), forKey: "uninvited") }
    }
    /// How many are here at the same time; 0: as many as suit the Dock
    static var crowd: Int {
        get { max(0, d.integer(forKey: "crowd")) }
        set { d.set(newValue, forKey: "crowd") }
    }
}
