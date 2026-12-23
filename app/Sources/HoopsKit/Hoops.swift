import Foundation
import LeagueKit
import NBAKit

/// Basketball outside the NBA, from ESPN: men's college basketball, Division I, and the WNBA. Their games
/// are the NBA's to read (the same answers, two halves in place of four quarters for the colleges), so
/// their scores and their box scores are NBAKit's; their teams, players, polls and conferences are asked
/// as any league's (`shared`).
public struct HoopsLibrary: Sendable {
    public static let league = League.collegeBasketball
    /// The league asked: the colleges unless another is given.
    public let league: League
    /// The periods of a game before overtime: two halves at college, four quarters in the WNBA.
    public var regulation: Int { league.college ? 2 : 4 }
    /// ESPN's number of the group of the teams of the NCAA tournament.
    static let tournamentGroup = 100
    /// The player columns of a box score: the NBA's, without the plus-minus the colleges do not count.
    public static let columns = ["MIN", "PTS", "REB", "AST", "STL", "BLK", "TO", "FG", "3PT", "FT", "PF"]
    /// The figures the players are ranked on: the NBA's, without the triple-doubles.
    public static let leaderStats = LeaderStat.allCases.filter { $0 != .tripleDoubles }

    public let shared: LeagueLibrary
    var web: Web { shared.web }

    public init(league: League = HoopsLibrary.league, web: Web = Web(), cache: DiskCache = DiskCache()) {
        self.league = league
        shared = LeagueLibrary(league, web: web, cache: cache)
    }

    /// The games of a day for a group of teams; with no day, those of the day ESPN takes for today, with
    /// the game days of the season. A Saturday of Division I has more than a hundred games.
    public static func scoreboardURL(day: String? = nil, group: Int = league.group ?? 50) -> URL {
        URL(string: "\(league.site)/scoreboard?" + (day.map { "dates=\($0)&" } ?? "") + "groups=\(group)&limit=400")!
    }

    /// The same of a league that is asked whole.
    public static func scoreboardURL(day: String? = nil, league: League) -> URL {
        guard let group = league.group else { return URL(string: "\(league.site)/scoreboard" + (day.map { "?dates=\($0)" } ?? ""))! }
        return URL(string: "\(league.site)/scoreboard?" + (day.map { "dates=\($0)&" } ?? "") + "groups=\(group)&limit=400")!
    }

    public func scoreboard(day: String? = nil) async -> Scoreboard? {
        guard let json = await web.optionalJSON(HoopsLibrary.scoreboardURL(day: day, league: league), timeout: 15) else { return nil }
        return Scoreboard(json)
    }

    /// A game in full: asked for each time, as it changes while the game is played.
    public func box(game: String) async -> BoxScore? {
        guard let json = await web.optionalJSON(URL(string: "\(league.site)/summary?event=\(game)")!, timeout: 10) else { return nil }
        let box = BoxScore(json, regulation: regulation)
        return box.id.isEmpty ? nil : box
    }

    /// The best players of the season on a figure. `teams`: ESPN's ids of the teams of Division I.
    public func leaders(_ stat: LeaderStat, teams: Set<String>) async -> [Leader]? {
        // A league's table holds its own players only, those who played enough.
        guard league.college else {
            return await shared.leaders(stat.rawValue, url: Leaders.url(stat, league: league.slug), current: true) { Leaders.parse($0, stat: stat) }
        }
        // A percentage has many more players at its top who played once.
        let asked = [.fieldGoalPct, .threePointPct, .freeThrowPct].contains(stat) ? 300 : 100
        return await shared.leaders(stat.rawValue, url: Leaders.url(stat, limit: asked, league: HoopsLibrary.league.slug), current: true) {
            HoopsLibrary.qualified(Leaders.parse($0, stat: stat), teams: teams)
        }
    }

    /// The players of a ranking who count: ESPN's table of the colleges ranks everyone, down to who
    /// played one game for a school of another division against a team of Division I. Kept: the
    /// players of Division I who played at least half as many games as the one who played most,
    /// ranked again, those level on the figure sharing a rank.
    static func qualified(_ leaders: [Leader], teams: Set<String>, keep: Int = 25) -> [Leader] {
        let most = leaders.compactMap { Int($0.games) }.max() ?? 0
        var kept = leaders.filter { (teams.isEmpty || teams.contains($0.teamID)) && (Int($0.games) ?? 0) * 2 >= most }.prefix(keep).map { $0 }
        for index in kept.indices {
            kept[index].rank = index > 0 && kept[index].value == kept[index - 1].value ? kept[index - 1].rank : index + 1
        }
        return kept
    }

    /// The games of the NCAA tournament of a season (the year it ends), which is played from the middle
    /// of March to the first Monday of April: the tournament's own group, asked day by day.
    public func tournament(season: Int) async -> [Game]? {
        guard let first = await web.optionalJSON(HoopsLibrary.scoreboardURL(day: "\(season)0320", group: HoopsLibrary.tournamentGroup), timeout: 15) else { return nil }
        let days = Scoreboard(first).days.filter { $0 >= "\(season)0314" && $0 <= "\(season)0410" && $0 != "\(season)0320" }
        let others = await withTaskGroup(of: [Game]?.self) { group -> [[Game]?] in
            for day in days {
                group.addTask {
                    await web.optionalJSON(HoopsLibrary.scoreboardURL(day: day, group: HoopsLibrary.tournamentGroup), timeout: 15).map { Scoreboard($0).games }
                }
            }
            var lists: [[Game]?] = []
            for await list in group { lists.append(list) }
            return lists
        }
        // A day missing would leave holes in the tree.
        guard !others.contains(where: { $0 == nil }) else { return nil }
        let games = (Scoreboard(first).games + others.flatMap { $0 ?? [] }).filter { MarchMadness.isGame($0) }
        return games.sorted { ($0.date, $0.id) < ($1.date, $1.id) }
    }
}
