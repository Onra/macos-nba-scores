import Foundation
import LeagueKit
import NBAKit

/// ESPN's public API for the National Hockey League: no key, no account.
public enum NHLAPI {
    public static func scoreboardURL(day: String? = nil) -> URL {
        URL(string: day.map { "\(League.nhl.site)/scoreboard?dates=\($0)" } ?? "\(League.nhl.site)/scoreboard")!
    }

    public static func summaryURL(game: String) -> URL {
        URL(string: "\(League.nhl.site)/summary?event=\(game)")!
    }

    /// The standings by division. `season`: the year it ends; 0 for the one being played.
    public static func standingsURL(season: Int = 0) -> URL {
        URL(string: "\(League.nhl.standings)?level=3" + (season > 0 ? "&season=\(season)" : ""))!
    }
}

/// A goalie a game is put down to.
public struct Goalie: Hashable, Sendable {
    /// ESPN's athlete id.
    public var athlete = ""
    /// "C. Hellebuyck"
    public var name = ""
    public var teamID = ""
    /// His game: "17 SV, .850"
    public var line = ""

    init?(_ json: JSON) {
        let a = json["athlete"]
        guard a["id"].exists else { return nil }
        athlete = a["id"].text
        name = a["shortName"].string ?? a["displayName"].text
        teamID = json["team"]["id"].string ?? a["team"]["id"].text
        var stats: [String: String] = [:]
        for stat in json["statistics"].array { stats[stat["abbreviation"].text] = stat["displayValue"].text }
        line = [stats["SV"].map { "\($0) SV" } ?? "", stats["SV%"] ?? ""].filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

/// A game of the NHL: what every game has (the teams, the score, the status), and its goalies.
public struct NHLGame: Identifiable, Hashable, Sendable {
    public var game = Game()
    /// The season, by the year it ends.
    public var season = 0
    /// The goalies the game is put down to, once it is over.
    public var win: Goalie?
    public var loss: Goalie?
    /// The round and the game of a playoff series: "East 1st Round - Game 3".
    public var round = ""
    /// The title of the recap, once it is over.
    public var headline = ""

    public var id: String { game.id }

    public init() {}

    public init(_ e: JSON) {
        game = Game(e)
        let comp = e["competitions"][0]
        season = e["season"]["year"].int ?? 0
        let featured = comp["status"]["featuredAthletes"].exists ? comp["status"]["featuredAthletes"] : e["status"]["featuredAthletes"]
        for featured in featured.array {
            switch featured["name"].text {
            case "winningGoalie": win = Goalie(featured)
            case "losingGoalie": loss = Goalie(featured)
            default: break
            }
        }
        round = comp["notes"][0]["headline"].text
        headline = comp["headlines"][0]["shortLinkText"].text
    }

    /// Decided after the third period: in overtime, or in a shootout.
    public var extraTime: Bool { game.state == .post && (game.detail.contains("OT") || game.detail.contains("SO")) }
    public var shootout: Bool { game.state == .post && game.detail.contains("SO") }
}

/// One answer of ESPN's scoreboard: the games of a day, and with no day asked, what "today" is.
public struct NHLScoreboard: Sendable {
    /// The day ESPN reports for now; empty when a given day was asked.
    public var day = ""
    /// The season, by the year it ends.
    public var season = 0
    public var seasonType = 0
    /// The game days of the season, sorted.
    public var days: [String] = []
    public var games: [NHLGame] = []

    public init(_ json: JSON) {
        day = GameDay.key(fromISO: json["day"]["date"].text)
        let league = json["leagues"][0]
        season = json["season"]["year"].int ?? league["season"]["year"].int ?? 0
        seasonType = json["season"]["type"].int ?? league["season"]["type"]["type"].int ?? 0
        days = league["calendar"].array.map { GameDay.key(fromISO: $0.string ?? $0["startDate"].text) }.filter(GameDay.isKey).sorted()
        games = json["events"].array.map { NHLGame($0) }.sorted { ($0.game.date, $0.id) < ($1.game.date, $1.id) }
    }
}

public extension [NHLGame] {
    var liveCount: Int { count { $0.game.state == .live } }
    /// A finished day never changes.
    var allFinal: Bool { !isEmpty && allSatisfy { $0.game.state == .post || $0.game.statusName == "STATUS_POSTPONED" } }
}
