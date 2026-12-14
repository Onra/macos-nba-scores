import Foundation

/// What a player did in a game, as a night's summary lists it.
public struct Performance: Identifiable, Hashable, Sendable {
    /// ESPN's athlete id.
    public var athlete = ""
    /// "J. Tatum"
    public var name = ""
    public var team = Team()
    /// ESPN's id of the game.
    public var game = ""
    /// His team won.
    public var won = false
    public var points = 0
    public var rebounds = 0
    public var assists = 0
    public var steals = 0
    public var blocks = 0

    public var id: String { "\(game):\(athlete.isEmpty ? name : athlete)" }

    /// The categories he reached ten in: three make a triple-double.
    public var doubles: Int {
        [points, rebounds, assists, steals, blocks].count { $0 >= 10 }
    }

    public var tripleDouble: Bool { doubles >= 3 }

    /// "36 PTS · 6 REB · 11 AST", with the steals and the blocks when they are part of the feat.
    public var line: String {
        var bits = ["\(points) PTS", "\(rebounds) REB", "\(assists) AST"]
        if steals >= 5 { bits.append("\(steals) STL") }
        if blocks >= 5 { bits.append("\(blocks) BLK") }
        return bits.joined(separator: " · ")
    }
}

/// The games of a night that are over, and what stood out in them.
public struct NightRecap: Sendable {
    /// The games that are over, in the order they were played.
    public var games: [Game] = []
    /// How many of them have their box score: the rest is still to come.
    public var counted = 0
    /// The best scorers of the night, the best first.
    public var scorers: [Performance] = []
    public var tripleDoubles: [Performance] = []
    /// The player with the most rebounds, and the one with the most assists.
    public var rebounder: Performance?
    public var passer: Performance?
    /// The games won by five points or fewer, or in overtime, the closest first.
    public var close: [Game] = []

    public init() {}

    /// `games`: the games of the night. `boxes`: the box scores had so far, by ESPN's id of the game.
    public init(games all: [Game], boxes: [String: BoxScore], scorers count: Int = 5) {
        games = all.filter { $0.state == .post }
        var lines: [Performance] = []
        for game in games {
            guard let box = boxes[game.id], box.state == .post else { continue }
            counted += 1
            let best = box.teams.compactMap(\.side.score).max() ?? 0
            for team in box.teams {
                let won = (team.side.score ?? 0) == best && box.teams.count { ($0.side.score ?? 0) == best } == 1
                for player in team.starters + team.bench {
                    func stat(_ label: String) -> Int { Int(player.stats[label] ?? "") ?? 0 }
                    lines.append(Performance(athlete: player.athlete, name: player.name, team: team.side.team, game: game.id,
                                             won: won, points: stat("PTS"), rebounds: stat("REB"), assists: stat("AST"),
                                             steals: stat("STL"), blocks: stat("BLK")))
                }
            }
        }
        // Among equals, the fuller line first.
        func before(_ a: Performance, _ b: Performance, by key: KeyPath<Performance, Int>) -> Bool {
            if a[keyPath: key] != b[keyPath: key] { return a[keyPath: key] > b[keyPath: key] }
            let (x, y) = (a.points + a.rebounds + a.assists, b.points + b.rebounds + b.assists)
            return x != y ? x > y : a.name < b.name
        }
        scorers = Array(lines.sorted { before($0, $1, by: \.points) }.prefix(count))
        tripleDoubles = lines.filter(\.tripleDouble).sorted { before($0, $1, by: \.points) }
        rebounder = lines.sorted { before($0, $1, by: \.rebounds) }.first.flatMap { $0.rebounds > 0 ? $0 : nil }
        passer = lines.sorted { before($0, $1, by: \.assists) }.first.flatMap { $0.assists > 0 ? $0 : nil }
        close = games.filter { NightRecap.margin($0).map { $0 <= 5 } == true || NightRecap.overtime($0) }
            .sorted { (NightRecap.margin($0) ?? 99) < (NightRecap.margin($1) ?? 99) }
    }

    /// By how many points a game was won.
    public static func margin(_ game: Game) -> Int? {
        guard let away = game.away.score, let home = game.home.score else { return nil }
        return abs(away - home)
    }

    /// "Final/OT", "Final/2OT"
    public static func overtime(_ game: Game) -> Bool {
        game.detail.contains("OT")
    }

    /// The night to tell of: today once a game of it is over, else the last day that had games.
    /// `days`: the days with a game, sorted. `today`: the day ESPN reports for now, with its games.
    public static func day(today: String, games: [Game]?, days: [String]) -> String? {
        if games?.contains(where: { $0.state == .post }) == true { return today }
        return days.last { $0 < today }
    }
}
