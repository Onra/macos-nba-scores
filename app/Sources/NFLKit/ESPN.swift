import Foundation
import NBAKit

/// ESPN's public API for the NFL: no key, no account.
public enum NFLAPI {
    static let site = "https://site.api.espn.com/apis/site/v2/sports/football/nfl"
    static let web = "https://site.web.api.espn.com/apis/common/v3/sports/football/nfl"

    /// With no week ESPN answers for the week being played, with the calendar of the season.
    /// `season`: the year it starts.
    public static func scoreboardURL(week: NFLWeek? = nil) -> URL {
        URL(string: week.map { "\(site)/scoreboard?dates=\($0.season)&seasontype=\($0.type)&week=\($0.number)" } ?? "\(site)/scoreboard")!
    }

    public static func summaryURL(game: String) -> URL {
        URL(string: "\(site)/summary?event=\(game)")!
    }

    /// The standings by division. `season`: the year it starts; nil for the current one.
    public static func standingsURL(season: Int? = nil) -> URL {
        let base = "https://site.api.espn.com/apis/v2/sports/football/nfl/standings?level=3&seasontype=2"
        return URL(string: season.map { "\(base)&season=\($0)" } ?? base)!
    }
}
