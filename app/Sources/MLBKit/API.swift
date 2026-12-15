import Foundation
import LeagueKit
import NBAKit

/// ESPN's public API for Major League Baseball: no key, no account.
public enum MLBAPI {
    /// With no day ESPN answers for the day it takes for today: in winter, the first day of spring training.
    public static func scoreboardURL(day: String? = nil) -> URL {
        URL(string: day.map { "\(League.mlb.site)/scoreboard?dates=\($0)" } ?? "\(League.mlb.site)/scoreboard")!
    }

    public static func summaryURL(game: String) -> URL {
        URL(string: "\(League.mlb.site)/summary?event=\(game)")!
    }

    /// The standings by division. `season`: the year it is played in.
    public static func standingsURL(season: Int) -> URL {
        URL(string: "\(League.mlb.standings)?level=3&season=\(season)")!
    }
}
