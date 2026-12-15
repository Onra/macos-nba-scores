// swift-tools-version: 6.0
// Built into "NBA Scores.app" by build.sh. The iOS app (../ios) uses the two kits: NBAKit, and NFLKit
// for the NFL, which the Mac app does not show.
import PackageDescription

let package = Package(
    name: "NBAScores",
    platforms: [.macOS("26.0"), .iOS("26.0")],
    products: [
        .library(name: "NBAKit", targets: ["NBAKit"]),
        .library(name: "LeagueKit", targets: ["LeagueKit"]),
        .library(name: "NFLKit", targets: ["NFLKit"]),
        .library(name: "MLBKit", targets: ["MLBKit"]),
        .library(name: "NHLKit", targets: ["NHLKit"]),
    ],
    targets: [
        // Data: ESPN parsing and formatting, no UI.
        .target(name: "NBAKit"),
        // What ESPN gives the same way for every league (a team, a player, the news, the search), on
        // what NBAKit has of ESPN: its lenient JSON, its fetches, its cache, its articles.
        .target(name: "LeagueKit", dependencies: ["NBAKit"]),
        // The NFL, MLB and the NHL: what each league has of its own.
        .target(name: "NFLKit", dependencies: ["NBAKit", "LeagueKit"]),
        .target(name: "MLBKit", dependencies: ["NBAKit", "LeagueKit"]),
        .target(name: "NHLKit", dependencies: ["NBAKit", "LeagueKit"]),
        .executableTarget(name: "NBAScores", dependencies: ["NBAKit"]),
        .testTarget(name: "NBAScoresTests", dependencies: ["NBAKit"], resources: [.copy("Fixtures")]),
        .testTarget(name: "NFLKitTests", dependencies: ["NFLKit", "LeagueKit"], resources: [.copy("Fixtures")]),
        .testTarget(name: "MLBKitTests", dependencies: ["MLBKit", "LeagueKit"], resources: [.copy("Fixtures")]),
        .testTarget(name: "NHLKitTests", dependencies: ["NHLKit", "LeagueKit"], resources: [.copy("Fixtures")]),
    ]
)
