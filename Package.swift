// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Dockwood",
    platforms: [.macOS(.v14)],
    targets: [.executableTarget(name: "Dockwood", path: "Sources/Dockwood")]
)
