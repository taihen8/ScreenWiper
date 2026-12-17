// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "ScreenWiper",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(name: "ScreenWiper", path: "Sources/MacCleaner")
    ]
)
