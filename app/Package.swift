// swift-tools-version: 6.0
// Built into "NBA Scores.app" by build.sh. The iOS app (../ios) uses the two kits: NBAKit, and NFLKit
// for the NFL, which the Mac app does not show.
import PackageDescription

let package = Package(
    name: "NBAScores",
    platforms: [.macOS("26.0"), .iOS("26.0")],
    products: [
        .library(name: "NBAKit", targets: ["NBAKit"]),
        .library(name: "NFLKit", targets: ["NFLKit"]),
    ],
    targets: [
        // Data: ESPN parsing and formatting, no UI.
        .target(name: "NBAKit"),
        // The NFL, on what NBAKit has of ESPN: its lenient JSON, its fetches, its cache, its articles.
        .target(name: "NFLKit", dependencies: ["NBAKit"]),
        .executableTarget(name: "NBAScores", dependencies: ["NBAKit"]),
        .testTarget(name: "NBAScoresTests", dependencies: ["NBAKit"], resources: [.copy("Fixtures")]),
        .testTarget(name: "NFLKitTests", dependencies: ["NFLKit"], resources: [.copy("Fixtures")]),
    ]
)
