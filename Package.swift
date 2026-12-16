// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "WatchU",
    defaultLocalization: "en",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "WatchU", targets: ["WatchU"])],
    dependencies: [.package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.11.0")],
    targets: [
        .executableTarget(name: "WatchU", dependencies: [.product(name: "Sparkle", package: "Sparkle")], resources: [
            .copy("Resources/Avatars"),
            .process("Resources/en.lproj"),
            .process("Resources/zh-Hans.lproj")
        ], linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path"])]),
        .testTarget(name: "WatchUTests", dependencies: ["WatchU"])
    ]
)
