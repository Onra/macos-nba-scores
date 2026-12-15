import Foundation
import LeagueKit
import NBAKit

/// What the app asks ESPN about the NHL alone: its days, its games, its standings. What every league is
/// asked the same way (teams, players, news, search) is `shared`.
public struct NHLLibrary: Sendable {
    public let shared: LeagueLibrary
    var web: Web { shared.web }
    var cache: DiskCache { shared.cache }

    public init(web: Web = Web(), cache: DiskCache = DiskCache()) {
        shared = LeagueLibrary(.nhl, web: web, cache: cache)
    }

    /// The games of a day; of the day ESPN takes for today when none is given.
    public func scoreboard(day: String? = nil) async -> NHLScoreboard? {
        guard let json = await web.optionalJSON(NHLAPI.scoreboardURL(day: day), timeout: 10) else { return nil }
        return NHLScoreboard(json)
    }

    /// A game in full: asked for each time, as it changes while the game is played.
    public func box(game: String) async -> NHLBox? {
        guard let json = await web.optionalJSON(NHLAPI.summaryURL(game: game), timeout: 10) else { return nil }
        let box = NHLBox(json)
        return box.id.isEmpty ? nil : box
    }

    /// The league's video of a game's highlights on YouTube, once the game is over.
    public func highlights(game id: String, away: Team, home: Team, date: Date) async -> URL? {
        await shared.video(id, query: NHLHighlights.query(away: away.nick, home: home.nick, date: date)) { videos in
            NHLHighlights.pick(videos, away: away.nick, home: home.nick, date: date)
        }
    }

    /// The best players of a season on a figure (the year it ends; 0 for the one being played).
    public func leaders(_ stat: NHLLeaderStat, season: Int = 0) async -> [Leader]? {
        await shared.leaders("\(stat.rawValue)-\(season)", url: stat.url(season: season), current: season == 0) { stat.parse($0) }
    }

    /// The standings of a season (the year it ends; 0 for the one being played), kept for 5 minutes; what
    /// was kept is the answer when ESPN can't be reached.
    public func standings(season: Int = 0, force: Bool = false) async -> NHLStandings? {
        let key = shared.key("standings-\(season)")
        let cached = cache.load(NHLStandings.self, key)
        if !force, let cached, cached.age < 300 { return cached.value }
        if let json = await web.optionalJSON(NHLAPI.standingsURL(season: season)) {
            let standings = NHLStandings(json)
            if !standings.isEmpty {
                cache.save(standings, key)
                return standings
            }
        }
        return cached?.value
    }
}
