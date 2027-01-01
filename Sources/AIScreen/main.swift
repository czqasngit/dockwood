import AppKit

// AIScreen --notify ok|fail|fireworks [text]: notify the running instance
if let i = CommandLine.arguments.firstIndex(of: "--notify"), CommandLine.arguments.count > i + 1 {
    DistributedNotificationCenter.default().postNotificationName(AppController.eventName, object: nil,
        userInfo: ["kind": CommandLine.arguments[i + 1], "text": CommandLine.arguments.dropFirst(i + 2).joined(separator: " ")], deliverImmediately: true)
    exit(0)
}

// Debug: AIScreen --sheet out.png renders every action into one image
if let i = CommandLine.arguments.firstIndex(of: "--sheet"), CommandLine.arguments.count > i + 1 {
    PoseSheet.write(to: CommandLine.arguments[i + 1])
    exit(0)
}

if let i = CommandLine.arguments.firstIndex(of: "--pets"), CommandLine.arguments.count > i + 1 {
    PoseSheet.writePets(to: CommandLine.arguments[i + 1])
    exit(0)
}

// Debug: AIScreen --bench simulates 5 minutes of everyday activity and reports the time spent per second
if CommandLine.arguments.contains("--bench") { PoseSheet.bench(CommandLine.arguments.contains("spring") ? .spring : .snow); exit(0) }

// Debug: AIScreen --cycle checks the automatic weather changes
if CommandLine.arguments.contains("--cycle") { exit(WeatherCycle.check() ? 0 : 1) }

// Debug: AIScreen --door out.png renders a trip through a door step by step
if let i = CommandLine.arguments.firstIndex(of: "--door"), CommandLine.arguments.count > i + 1 {
    _ = NSApplication.shared
    PoseSheet.writeDoor(to: CommandLine.arguments[i + 1])
    exit(0)
}

// Debug: AIScreen --spring out.png renders spring arriving after deep snow
if let i = CommandLine.arguments.firstIndex(of: "--spring"), CommandLine.arguments.count > i + 1 {
    _ = NSApplication.shared
    PoseSheet.writeSpring(to: CommandLine.arguments[i + 1])
    exit(0)
}

// Debug: AIScreen --trees out.png renders the trees in every kind of weather
if let i = CommandLine.arguments.firstIndex(of: "--trees"), CommandLine.arguments.count > i + 1 {
    _ = NSApplication.shared
    PoseSheet.writeTrees(to: CommandLine.arguments[i + 1])
    exit(0)
}

// Debug: AIScreen --fireworks out.png renders the countdown and fireworks offscreen
if let i = CommandLine.arguments.firstIndex(of: "--fireworks"), CommandLine.arguments.count > i + 1 {
    _ = NSApplication.shared
    PoseSheet.writeFireworks(to: CommandLine.arguments[i + 1])
    exit(0)
}

// Debug: AIScreen --play fight|build out.png fast-forwards an interaction offscreen and writes a storyboard
if let i = CommandLine.arguments.firstIndex(of: "--play"), CommandLine.arguments.count > i + 2 {
    PoseSheet.writePlay(CommandLine.arguments[i + 1], to: CommandLine.arguments[i + 2])
    exit(0)
}

// Debug: AIScreen --moves|--outfits out.png renders weather moves and mishaps, or everybody's clothes for each weather
if let i = CommandLine.arguments.firstIndex(where: { $0 == "--moves" || $0 == "--outfits" }), CommandLine.arguments.count > i + 1 {
    CommandLine.arguments[i] == "--moves" ? PoseSheet.writeMoves(to: CommandLine.arguments[i + 1]) : PoseSheet.writeOutfits(to: CommandLine.arguments[i + 1])
    exit(0)
}

// Debug: AIScreen --snow out.png renders the snowflake styles and piled snow
if let i = CommandLine.arguments.firstIndex(of: "--snow"), CommandLine.arguments.count > i + 1 {
    PoseSheet.writeSnow(to: CommandLine.arguments[i + 1])
    exit(0)
}

// Debug: AIScreen --flakes out.png renders the 3D crystals and the snow depth settings
if let i = CommandLine.arguments.firstIndex(of: "--flakes"), CommandLine.arguments.count > i + 1 {
    _ = NSApplication.shared
    PoseSheet.writeFlakes(to: CommandLine.arguments[i + 1])
    exit(0)
}

// Debug: AIScreen --weather out.png renders the other kinds of weather
if let i = CommandLine.arguments.firstIndex(of: "--weather"), CommandLine.arguments.count > i + 1 {
    _ = NSApplication.shared
    PoseSheet.writeWeathers(to: CommandLine.arguments[i + 1])
    exit(0)
}

// Debug: AIScreen --landing out.png shows snowflakes settling on the Dock
if let i = CommandLine.arguments.firstIndex(of: "--landing"), CommandLine.arguments.count > i + 1 {
    _ = NSApplication.shared
    PoseSheet.writeLanding(to: CommandLine.arguments[i + 1])
    exit(0)
}

// Debug: AIScreen --motion out.png renders movements frame by frame
if let i = CommandLine.arguments.firstIndex(of: "--motion"), CommandLine.arguments.count > i + 1 {
    PoseSheet.writeMotion(to: CommandLine.arguments[i + 1])
    exit(0)
}

// Debug: AIScreen --stress checks window following and visits under rough conditions
if CommandLine.arguments.contains("--stress") { PoseSheet.stress(); exit(0) }

// Debug: AIScreen --switch checks that characters stay on windows while others come to the front
if CommandLine.arguments.contains("--switch") { PoseSheet.switching(); exit(0) }

// Debug: AIScreen --visit out.png renders a trip to a window and back
if let i = CommandLine.arguments.firstIndex(of: "--visit"), CommandLine.arguments.count > i + 1 {
    PoseSheet.writeVisit(to: CommandLine.arguments[i + 1])
    exit(0)
}

// Debug: AIScreen --ledges out.png renders weather on pretend windows
if let i = CommandLine.arguments.firstIndex(of: "--ledges"), CommandLine.arguments.count > i + 1 {
    PoseSheet.writeLedges(to: CommandLine.arguments[i + 1])
    exit(0)
}

let app = NSApplication.shared
let delegate = AppController()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
