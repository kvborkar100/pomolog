// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Pomolog",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "Pomolog",
            path: "Sources/Pomolog",
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        ),
        // Swift Testing suite. Needs a full Xcode toolchain to run (`swift test`):
        // the Command Line Tools alone don't ship the Testing macro plugin.
        .testTarget(
            name: "PomologTests",
            dependencies: ["Pomolog"],
            path: "Tests/PomologTests"
        )
    ]
)
