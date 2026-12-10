// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "CollegePomodoro",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "CollegePomodoro", targets: ["CollegePomodoro"]),
        .executable(name: "cpomo-mac-cli", targets: ["cpomo-mac-cli"]),
    ],
    targets: [
        .target(name: "PomodoroCore", linkerSettings: [.linkedLibrary("sqlite3")]),
        .executableTarget(name: "CollegePomodoro", dependencies: ["PomodoroCore"]),
        .executableTarget(name: "cpomo-mac-cli", dependencies: ["PomodoroCore"]),
        .testTarget(name: "PomodoroCoreTests", dependencies: ["PomodoroCore"]),
    ],
    swiftLanguageModes: [.v5]
)
