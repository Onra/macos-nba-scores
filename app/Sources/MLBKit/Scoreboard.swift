import Foundation
import NBAKit

/// A pitcher named on a game: the one expected to start it, or the one it is put down to.
public struct Pitcher: Hashable, Sendable {
    /// ESPN's athlete id.
    public var athlete = ""
    /// "G. Jax"
    public var name = ""
    public var teamID = ""
    /// His season: "8-10, 3.53" for a starter, "3-2, 40 SV" for the one who closed.
    public var line = ""

    init?(_ json: JSON) {
        let a = json["athlete"]
        guard a["id"].exists else { return nil }
        athlete = a["id"].text
        name = a["shortName"].string ?? a["displayName"].text
        teamID = json["team"]["id"].string ?? a["team"]["id"].text
        var stats: [String: String] = [:]
        for stat in json["statistics"].array { stats[stat["abbreviation"].text] = stat["displayValue"].text }
        let record = a["record"].string ?? (stats["W"].map { "\($0)-\(stats["L"] ?? "0")" } ?? "")
        // The summary of a game says "3-2" and "40"; its scoreboard, "(8-10, 3.53)".
        if let written = json["record"].string {
            line = written.trimmingCharacters(in: CharacterSet(charactersIn: "()"))
        } else if json["name"].text == "savingPitcher" {
            line = (a["saves"].string ?? stats["SV"]).map { "\($0) SV" } ?? ""
        } else {
            line = [record, stats["ERA"] ?? ""].filter { !$0.isEmpty }.joined(separator: ", ")
        }
    }
}

/// Where an at-bat stands in a game being played.
public struct Diamond: Hashable, Sendable {
    public var balls = 0
    public var strikes = 0
    public var outs = 0
    public var first = false
    public var second = false
    public var third = false
    public var batter = ""
    public var pitcher = ""

    init?(_ json: JSON) {
        guard json.exists else { return nil }
        balls = json["balls"].int ?? 0
        strikes = json["strikes"].int ?? 0
        outs = json["outs"].int ?? 0
        first = json["onFirst"].bool == true
        second = json["onSecond"].bool == true
        third = json["onThird"].bool == true
        batter = json["batter"]["athlete"]["shortName"].text
        pitcher = json["pitcher"]["athlete"]["shortName"].text
    }

    /// "2-1, 2 outs"
    public var count: String { "\(balls)-\(strikes), \(outs == 1 ? "1 out" : "\(outs) outs")" }
}

/// A game of Major League Baseball: what every game has (the teams, the score, the status), and what
/// baseball adds: the hits and the errors, the pitchers, the bases.
public struct MLBGame: Identifiable, Hashable, Sendable {
    public var game = Game()
    /// The season, by the year it is played in.
    public var season = 0
    public var awayHits: Int?
    public var homeHits: Int?
    public var awayErrors: Int?
    public var homeErrors: Int?
    /// The pitchers expected to start, before the game.
    public var awayStarter: Pitcher?
    public var homeStarter: Pitcher?
    /// The pitchers the game is put down to, once it is over.
    public var win: Pitcher?
    public var loss: Pitcher?
    public var save: Pitcher?
    /// While the game is played.
    public var diamond: Diamond?
    /// The round and the game of a playoff series: "World Series - Game 5".
    public var round = ""
    /// The title of the recap, once it is over.
    public var headline = ""

    public var id: String { game.id }

    public init() {}

    public init(_ e: JSON) {
        game = Game(e)
        let comp = e["competitions"][0]
        season = e["season"]["year"].int ?? 0
        for c in comp["competitors"].array {
            var stats: [String: Int] = [:]
            for stat in c["statistics"].array { stats[stat["name"].text] = Int(stat["displayValue"].text) }
            let starter = c["probables"].array.first.flatMap { Pitcher($0) }
            if c["homeAway"].text == "home" {
                (homeHits, homeErrors, homeStarter) = (stats["hits"], stats["errors"], starter)
            } else {
                (awayHits, awayErrors, awayStarter) = (stats["hits"], stats["errors"], starter)
            }
        }
        // The pitchers of the decision are on the game's status, not on the event's.
        let featured = comp["status"]["featuredAthletes"].exists ? comp["status"]["featuredAthletes"] : e["status"]["featuredAthletes"]
        for featured in featured.array {
            switch featured["name"].text {
            case "winningPitcher": win = Pitcher(featured)
            case "losingPitcher": loss = Pitcher(featured)
            case "savingPitcher": save = Pitcher(featured)
            default: break
            }
        }
        diamond = game.state == .live ? Diamond(comp["situation"]) : nil
        round = comp["notes"][0]["headline"].text
        headline = comp["headlines"][0]["shortLinkText"].text
    }

    /// Extra innings: "Final/11".
    public var extras: Bool { game.detail.contains("/") }
}

/// One answer of ESPN's scoreboard: the games of a day, and the calendar of the season the day is in.
public struct MLBScoreboard: Sendable {
    /// The day ESPN reports for now; empty when a given day was asked.
    public var day = ""
    /// The season of the calendar, by the year it is played in.
    public var season = 0
    public var seasonType = 0
    /// The first and the last day of the season, spring training and playoffs included.
    public var first = ""
    public var last = ""
    /// The days of the season with no game: ESPN lists those, where it lists the game days of the NBA.
    public var off: Set<String> = []
    public var games: [MLBGame] = []

    public init(_ json: JSON) {
        day = GameDay.key(fromISO: json["day"]["date"].text)
        let league = json["leagues"][0]
        season = league["season"]["year"].int ?? json["season"]["year"].int ?? 0
        seasonType = json["season"]["type"].int ?? league["season"]["type"]["type"].int ?? 0
        first = GameDay.key(fromISO: league["calendarStartDate"].text)
        // The calendar ends at 08:00 UTC of the day after the last one.
        last = GameDay.key(GameDay.key(fromISO: league["calendarEndDate"].text), plus: -1)
        off = Set(league["calendar"].array.map { GameDay.key(fromISO: $0.string ?? $0["startDate"].text) }.filter(GameDay.isKey))
        games = json["events"].array.map { MLBGame($0) }.sorted { ($0.game.date, $0.id) < ($1.game.date, $1.id) }
    }

    /// Every day of the season, and those of them with a game.
    public var days: [String] { GameDay.isKey(first) && GameDay.isKey(last) ? GameDay.range(from: first, to: last) : [] }
    public var gameDays: Set<String> { Set(days).subtracting(off) }
}

public extension [MLBGame] {
    var liveCount: Int { count { $0.game.state == .live } }
    /// A finished day never changes.
    var allFinal: Bool { !isEmpty && allSatisfy { $0.game.state == .post || $0.game.statusName == "STATUS_POSTPONED" } }
}
