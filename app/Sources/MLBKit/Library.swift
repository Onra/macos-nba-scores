import Foundation
import LeagueKit
import NBAKit

/// What the app asks ESPN about Major League Baseball alone: its days, its games, its standings. What
/// every league is asked the same way (teams, players, news, search) is `shared`.
public struct MLBLibrary: Sendable {
    public let shared: LeagueLibrary
    var web: Web { shared.web }
    var cache: DiskCache { shared.cache }

    public init(web: Web = Web(), cache: DiskCache = DiskCache()) {
        shared = LeagueLibrary(.mlb, web: web, cache: cache)
    }

    /// The games of a day; of the day ESPN takes for today when none is given.
    public func scoreboard(day: String? = nil) async -> MLBScoreboard? {
        guard let json = await web.optionalJSON(MLBAPI.scoreboardURL(day: day), timeout: 10) else { return nil }
        return MLBScoreboard(json)
    }

    /// A game in full: asked for each time, as it changes while the game is played.
    public func box(game: String) async -> MLBBox? {
        guard let json = await web.optionalJSON(MLBAPI.summaryURL(game: game), timeout: 10) else { return nil }
        let box = MLBBox(json)
        return box.id.isEmpty ? nil : box
    }

    /// The league's video of a game's highlights on YouTube, once the game is over.
    public func highlights(game id: String, away: Team, home: Team, date: Date, season: Int) async -> URL? {
        let query = MLBHighlights.query(away: away.nick, home: home.nick, date: date, season: season)
        return await shared.video(id, query: query) { videos in
            MLBHighlights.pick(videos, away: away.nick, home: home.nick, date: date, season: season)
        }
    }

    /// The best players of a season on a figure. `current`: the season is being played, and its figures move.
    public func leaders(_ stat: MLBLeaderStat, season: Int, current: Bool) async -> [Leader]? {
        await shared.leaders("\(stat.rawValue)-\(season)", url: stat.url(season: season), current: current) { stat.parse($0) }
    }

    /// The standings of a season (the year it is played in), kept for 5 minutes; what was kept is the
    /// answer when ESPN can't be reached.
    public func standings(season: Int, force: Bool = false) async -> MLBStandings? {
        let key = shared.key("standings-\(season)")
        let cached = cache.load(MLBStandings.self, key)
        if !force, let cached, cached.age < 300 { return cached.value }
        if let json = await web.optionalJSON(MLBAPI.standingsURL(season: season)) {
            let standings = MLBStandings(json)
            if !standings.isEmpty {
                cache.save(standings, key)
                return standings
            }
        }
        return cached?.value
    }
}
