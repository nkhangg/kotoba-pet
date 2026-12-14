// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "KotobaPet",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "KotobaPet", targets: ["KotobaPet"])],
    targets: [
        .target(name: "KotobaCore"),
        .executableTarget(name: "KotobaPet", dependencies: ["KotobaCore"]),
        .testTarget(name: "KotobaCoreTests", dependencies: ["KotobaCore"]),
    ],
    swiftLanguageModes: [.v5]
)
