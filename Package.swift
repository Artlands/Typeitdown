// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Typeitdown",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "Typeitdown", targets: ["Typeitdown"])
    ],
    targets: [
        .executableTarget(
            name: "Typeitdown",
            path: "Sources/Typeitdown",
            resources: [
                .copy("Resources/WebEditor"),
                .copy("Resources/SampleWelcome.md")
            ]
        ),
        .testTarget(name: "TypeitdownTests", dependencies: ["Typeitdown"])
    ]
)
