// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Pomodoro",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "Pomodoro",
            path: "Sources/Pomodoro",
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        ),
        // Swift Testing suite. Needs a full Xcode toolchain to run (`swift test`):
        // the Command Line Tools alone don't ship the Testing macro plugin.
        .testTarget(
            name: "PomodoroTests",
            dependencies: ["Pomodoro"],
            path: "Tests/PomodoroTests"
        )
    ]
)
