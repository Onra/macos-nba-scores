// swift-tools-version: 6.0
// Built into "NBA Scores.app" by build.sh. The iOS app (../ios) uses every kit: NBAKit, and those of
// the other leagues and of the colleges, which the Mac app does not show.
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
        .library(name: "HoopsKit", targets: ["HoopsKit"]),
        .library(name: "SoccerKit", targets: ["SoccerKit"]),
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
        // College basketball. College football is the NFL's kit asked of another league; the polls and
        // the conferences both have are in LeagueKit.
        .target(name: "HoopsKit", dependencies: ["NBAKit", "LeagueKit"]),
        // Football as the rest of the world plays it: the Champions League.
        .target(name: "SoccerKit", dependencies: ["NBAKit", "LeagueKit"]),
        .executableTarget(name: "NBAScores", dependencies: ["NBAKit"]),
        .testTarget(name: "NBAScoresTests", dependencies: ["NBAKit"], resources: [.copy("Fixtures")]),
        .testTarget(name: "NFLKitTests", dependencies: ["NFLKit", "LeagueKit"], resources: [.copy("Fixtures")]),
        .testTarget(name: "MLBKitTests", dependencies: ["MLBKit", "LeagueKit"], resources: [.copy("Fixtures")]),
        .testTarget(name: "NHLKitTests", dependencies: ["NHLKit", "LeagueKit"], resources: [.copy("Fixtures")]),
        .testTarget(name: "HoopsKitTests", dependencies: ["HoopsKit", "LeagueKit"], resources: [.copy("Fixtures")]),
        .testTarget(name: "SoccerKitTests", dependencies: ["SoccerKit", "LeagueKit"], resources: [.copy("Fixtures")]),
    ]
)
