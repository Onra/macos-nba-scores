import Foundation
import LeagueKit
import NBAKit

/// A figure the players of the league are ranked on.
public enum NHLLeaderStat: String, CaseIterable, Sendable, Codable {
    case points, goals, assists, plusMinus, powerPlayGoals
    case wins, savePct, shutouts

    public var title: String {
        switch self {
        case .points: "Points"
        case .goals: "Goals"
        case .assists: "Assists"
        case .plusMinus: "Plus/minus"
        case .powerPlayGoals: "Power play goals"
        case .wins: "Goalie wins"
        case .savePct: "Save %"
        case .shutouts: "Shutouts"
        }
    }

    /// What stands under the figure.
    public var unit: String {
        switch self {
        case .points: "PTS"
        case .goals: "G"
        case .assists: "A"
        case .plusMinus: "+/-"
        case .powerPlayGoals: "PPG"
        case .wins: "W"
        case .savePct: "SV%"
        case .shutouts: "SO"
        }
    }

    /// Where ESPN keeps the figure in its table of the players: the group, and the name of the column.
    var column: (group: String, name: String) {
        switch self {
        case .points: ("offensive", "points")
        case .goals: ("offensive", "goals")
        case .assists: ("offensive", "assists")
        case .plusMinus: ("general", "plusMinus")
        case .powerPlayGoals: ("offensive", "powerPlayGoals")
        case .wins: ("general", "wins")
        case .savePct: ("defensive", "savePct")
        case .shutouts: ("defensive", "shutouts")
        }
    }

    /// ESPN's table of the players ranked on the figure, the best first.
    /// `season`: the year it ends; 0 for the one being played.
    public func url(season: Int = 0, limit: Int = 25) -> URL {
        var address = "\(League.nhl.web)/statistics/byathlete?isqualified=true&page=1&limit=\(limit)&sort=\(column.group).\(column.name)%3Adesc"
        if season > 0 { address += "&season=\(season)&seasontype=2" }
        return URL(string: address)!
    }

    public func parse(_ json: JSON) -> [Leader] {
        Leaders.parse(json, group: column.group, name: column.name)
    }
}

/// The highlights of a game, which the league posts on its YouTube channel: "Devils vs. Bruins | NHL
/// Highlights | Dec 12, 2026".
public enum NHLHighlights {
    /// "Dec 12, 2026", by the East Coast's clock, as the league dates its games.
    static func day(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "America/New_York")
        formatter.dateFormat = "MMM d, yyyy"
        return formatter.string(from: date)
    }

    public static func query(away: String, home: String, date: Date) -> String {
        "\(away) vs. \(home) NHL Highlights \(day(date))"
    }

    /// The league's highlights of a game among the videos of a page: the one that names both teams and
    /// the day. `away`, `home`: the teams' nicknames, "Bruins".
    public static func pick(_ videos: [Video], away: String, home: String, date: Date) -> Video? {
        guard !away.isEmpty, !home.isEmpty else { return nil }
        return videos.first { video in
            video.title.localizedCaseInsensitiveContains(away) && video.title.localizedCaseInsensitiveContains(home)
                && video.title.localizedCaseInsensitiveContains("highlights") && video.title.contains(day(date))
        }
    }
}
