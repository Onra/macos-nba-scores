import Foundation
import LeagueKit
import NBAKit

/// A figure the players of the league are ranked on.
public enum MLBLeaderStat: String, CaseIterable, Sendable, Codable {
    case average, homeRuns, runsBattedIn, hits, stolenBases, ops
    case wins, era, strikeouts, saves, whip

    public var title: String {
        switch self {
        case .average: "Batting average"
        case .homeRuns: "Home runs"
        case .runsBattedIn: "RBI"
        case .hits: "Hits"
        case .stolenBases: "Stolen bases"
        case .ops: "OPS"
        case .wins: "Wins"
        case .era: "ERA"
        case .strikeouts: "Strikeouts"
        case .saves: "Saves"
        case .whip: "WHIP"
        }
    }

    /// What stands under the figure.
    public var unit: String {
        switch self {
        case .average: "AVG"
        case .homeRuns: "HR"
        case .runsBattedIn: "RBI"
        case .hits: "H"
        case .stolenBases: "SB"
        case .ops: "OPS"
        case .wins: "W"
        case .era: "ERA"
        case .strikeouts: "K"
        case .saves: "SV"
        case .whip: "WHIP"
        }
    }

    /// Where ESPN keeps the figure: the table, the name of the column, and whether the lowest is the
    /// best, as for the runs a pitcher gives up.
    var column: (group: String, name: String, lowest: Bool) {
        switch self {
        case .average: ("batting", "avg", false)
        case .homeRuns: ("batting", "homeRuns", false)
        case .runsBattedIn: ("batting", "RBIs", false)
        case .hits: ("batting", "hits", false)
        case .stolenBases: ("batting", "stolenBases", false)
        case .ops: ("batting", "OPS", false)
        case .wins: ("pitching", "wins", false)
        case .era: ("pitching", "ERA", true)
        case .strikeouts: ("pitching", "strikeouts", false)
        case .saves: ("pitching", "saves", false)
        case .whip: ("pitching", "WHIP", true)
        }
    }

    /// ESPN's table of the players ranked on the figure, the best first. `season`: the year it is played in.
    public func url(season: Int, limit: Int = 25) -> URL {
        let column = column
        // The saves are those of relievers, who do not pitch enough innings to be ranked on the rest.
        let qualified = self == .saves ? "false" : "true"
        return URL(string: "\(League.mlb.web)/statistics/byathlete?isqualified=\(qualified)&page=1&limit=\(limit)"
            + "&category=\(column.group)&sort=\(column.group).\(column.name)%3A\(column.lowest ? "asc" : "desc")"
            + "&season=\(season)&seasontype=2")!
    }

    public func parse(_ json: JSON) -> [Leader] {
        Leaders.parse(json, group: column.group, name: column.name)
    }
}

/// The highlights of a game, which the league posts on its YouTube channel: "ATHLETICS vs. RAYS:
/// Official Full Game Highlights (September 15) | 2026 MLB Season".
public enum MLBHighlights {
    /// What the league's titles call a team, when it is not its nickname.
    static let aliases = ["Diamondbacks": "D-backs"]

    /// "September 15", by the East Coast's clock, as the league dates its games.
    static func day(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "America/New_York")
        formatter.dateFormat = "MMMM d"
        return formatter.string(from: date)
    }

    public static func query(away: String, home: String, date: Date, season: Int) -> String {
        "\(aliases[away] ?? away) vs. \(aliases[home] ?? home) Official Full Game Highlights (\(day(date))) \(season) MLB Season"
    }

    /// The league's highlights of a game among the videos of a page: the one that names both teams, the
    /// day and the season. Two teams play each other three or four days in a row, so the day counts.
    /// `away`, `home`: the teams' nicknames, "Rays".
    public static func pick(_ videos: [Video], away: String, home: String, date: Date, season: Int) -> Video? {
        func names(_ title: String, _ team: String) -> Bool {
            !team.isEmpty && (title.localizedCaseInsensitiveContains(team) || aliases[team].map { title.localizedCaseInsensitiveContains($0) } == true)
        }
        return videos.first { video in
            names(video.title, away) && names(video.title, home) && video.title.localizedCaseInsensitiveContains("highlights")
                && video.title.contains("(\(day(date)))") && video.title.contains(String(season))
        }
    }
}
