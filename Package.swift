// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "KineticEngine",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "KineticEngine", targets: ["KineticEngine"])
    ],
    targets: [
        .executableTarget(
            name: "KineticEngine",
            path: "Sources/KineticEngine"
        )
    ]
)
