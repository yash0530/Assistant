// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Assistant",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "Assistant", targets: ["Assistant"])
    ],
    dependencies: [],
    targets: [
        .executableTarget(
            name: "Assistant",
            dependencies: [],
            path: "Sources/Assistant"
        )
    ]
)
