import Foundation
import NBAKit

/// Everything the app asks ESPN about the NFL, with what is kept of the answers.
public struct NFLLibrary: Sendable {
    static let day: TimeInterval = 86400

    let web: Web
    let cache: DiskCache

    public init(web: Web = Web(), cache: DiskCache = DiskCache()) {
        self.web = web
        self.cache = cache
    }

    // MARK: Scores

    /// The games of a week; of the week being played when none is given.
    public func scoreboard(week: NFLWeek? = nil) async -> NFLScoreboard? {
        guard let json = await web.optionalJSON(NFLAPI.scoreboardURL(week: week), timeout: 10) else { return nil }
        return NFLScoreboard(json)
    }

    // MARK: Teams

    /// The 32 teams of today, kept for 30 days.
    public func teams() async -> [TeamRef] {
        if let teams = cache.fresh([TeamRef].self, "nfl/teams", maxAge: 30 * NFLLibrary.day) { return teams }
        if let json = await web.optionalJSON(URL(string: "\(NFLAPI.site)/teams")!) {
            let teams = Teams.parse(json)
            if !teams.isEmpty {
                cache.save(teams, "nfl/teams")
                return teams
            }
        }
        return cache.load([TeamRef].self, "nfl/teams")?.value ?? []
    }

    // MARK: Standings

    /// The standings of a season (the year it starts; 0 for the one being played), kept for 5 minutes;
    /// what was kept is the answer when ESPN can't be reached.
    public func standings(season: Int = 0, force: Bool = false) async -> NFLStandings? {
        let key = "nfl/standings-\(season)"
        let cached = cache.load(NFLStandings.self, key)
        if !force, let cached, cached.age < 300 { return cached.value }
        if let json = await web.optionalJSON(NFLAPI.standingsURL(season: season > 0 ? season : nil)) {
            let standings = NFLStandings(json)
            if !standings.isEmpty {
                cache.save(standings, key)
                return standings
            }
        }
        return cached?.value
    }
}
