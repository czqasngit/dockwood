// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "AIScreen",
    platforms: [.macOS(.v14)],
    targets: [.executableTarget(name: "AIScreen", path: "Sources/AIScreen")]
)
