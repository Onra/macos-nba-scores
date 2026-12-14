// swift-tools-version: 6.0
// Built into "NBA Scores.app" by build.sh. The iOS app (../ios) uses NBAKit alone.
import PackageDescription

let package = Package(
    name: "NBAScores",
    platforms: [.macOS("26.0"), .iOS("26.0")],
    products: [
        .library(name: "NBAKit", targets: ["NBAKit"]),
    ],
    targets: [
        // Data: ESPN parsing and formatting, no UI.
        .target(name: "NBAKit"),
        .executableTarget(name: "NBAScores", dependencies: ["NBAKit"]),
        .testTarget(name: "NBAScoresTests", dependencies: ["NBAKit"], resources: [.copy("Fixtures")]),
    ]
)
