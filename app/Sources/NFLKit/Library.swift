import Foundation
import LeagueKit
import NBAKit

/// What the app asks ESPN about football alone: its weeks, its games, its standings, its playoffs. What
/// every league is asked the same way (teams, players, news, search) is `shared`. The NFL's, or college
/// football's when that league is given.
public struct NFLLibrary: Sendable {
    public let shared: LeagueLibrary
    var web: Web { shared.web }
    var cache: DiskCache { shared.cache }

    var league: League { shared.league }

    public init(league: League = .nfl, web: Web = Web(), cache: DiskCache = DiskCache()) {
        shared = LeagueLibrary(league, web: web, cache: cache)
    }

    // MARK: Scores

    /// The games of a week; of the week being played when none is given.
    public func scoreboard(week: NFLWeek? = nil) async -> NFLScoreboard? {
        guard let json = await web.optionalJSON(NFLAPI.scoreboardURL(week: week, league: league), timeout: 15) else { return nil }
        return NFLScoreboard(json)
    }

    /// A game in full: asked for each time, as it changes while the game is played.
    public func box(game: String) async -> NFLBox? {
        guard let json = await web.optionalJSON(NFLAPI.summaryURL(game: game, league: league), timeout: 10) else { return nil }
        let box = NFLBox(json)
        return box.id.isEmpty ? nil : box
    }

    /// The league's video of a game's highlights on YouTube, once the game is over.
    /// `round`: the round of a playoff game, nil for a game of the regular season.
    public func highlights(game id: String, away: Team, home: Team, season: Int, week: Int, round: String?) async -> URL? {
        let query = Highlights.query(away: away.fullName, home: home.fullName, season: season, week: week, round: round)
        return await shared.video(id, query: query) { videos in
            Highlights.pick(videos, away: away.nick, home: home.nick, season: season, week: week, round: round)
        }
    }

    /// The playoffs of a season, round by round: the wild cards, the divisional round, the conference
    /// championships, the Super Bowl. A round not played yet comes with no game, or with games whose
    /// teams are still to be known.
    public func playoffs(season: Int) async -> [NFLRound]? {
        let boards = await withTaskGroup(of: (Int, NFLScoreboard?).self) { group -> [Int: NFLScoreboard] in
            for number in 1...5 {
                group.addTask {
                    let week = NFLWeek(season: season, type: 3, number: number)
                    return (number, await scoreboard(week: week))
                }
            }
            var boards: [Int: NFLScoreboard] = [:]
            for await (number, board) in group { boards[number] = board }
            return boards
        }
        guard !boards.isEmpty else { return nil }
        return NFLRound.rounds(boards)
    }

    /// The best players of a season on a figure (the year it starts; 0 for the one being played).
    public func leaders(_ stat: NFLLeaderStat, season: Int = 0) async -> [Leader]? {
        await shared.leaders("\(stat.rawValue)-\(season)", url: stat.url(season: season, league: league), current: season == 0) { stat.parse($0) }
    }

    // MARK: Standings

    /// The standings of a season (the year it starts; 0 for the one being played), kept for 5 minutes;
    /// what was kept is the answer when ESPN can't be reached.
    public func standings(season: Int = 0, force: Bool = false) async -> NFLStandings? {
        let key = shared.key("standings-\(season)")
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
