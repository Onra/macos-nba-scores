import Foundation
import LeagueKit
import NBAKit

/// ESPN's public API for football: no key, no account. The NFL's unless another league is named: college
/// football is asked the same way, for the teams of the FBS alone.
public enum NFLAPI {
    /// What limits an answer to the group of teams a college league is followed by, and lifts ESPN's
    /// limit on the games of one answer: a week of the FBS has more than fifty.
    static func group(_ league: League) -> String {
        league.group.map { "groups=\($0)&limit=300" } ?? ""
    }

    /// With no week ESPN answers for the week being played, with the calendar of the season.
    /// `season`: the year it starts.
    public static func scoreboardURL(week: NFLWeek? = nil, league: League = .nfl) -> URL {
        let asked = [week.map { "dates=\($0.season)&seasontype=\($0.type)&week=\($0.number)" } ?? "", group(league)].filter { !$0.isEmpty }
        return URL(string: "\(league.site)/scoreboard" + (asked.isEmpty ? "" : "?" + asked.joined(separator: "&")))!
    }

    public static func summaryURL(game: String, league: League = .nfl) -> URL {
        URL(string: "\(league.site)/summary?event=\(game)")!
    }

    /// The standings by division. `season`: the year it starts; nil for the current one.
    public static func standingsURL(season: Int? = nil) -> URL {
        let base = "\(League.nfl.standings)?level=3&seasontype=2"
        return URL(string: season.map { "\(base)&season=\($0)" } ?? base)!
    }
}
