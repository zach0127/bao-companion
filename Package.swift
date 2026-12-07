// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Bao",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(name: "Bao", path: "Sources/Bao")
    ]
)
