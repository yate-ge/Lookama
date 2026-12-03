// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "WatchU",
    defaultLocalization: "en",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "WatchU", targets: ["WatchU"])],
    targets: [
        .executableTarget(name: "WatchU", resources: [
            .copy("Resources/Avatars"),
            .process("Resources/en.lproj"),
            .process("Resources/zh-Hans.lproj")
        ]),
        .testTarget(name: "WatchUTests", dependencies: ["WatchU"])
    ]
)
