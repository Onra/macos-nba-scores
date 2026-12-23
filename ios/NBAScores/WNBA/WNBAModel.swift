import HoopsKit
import LeagueKit
import NBAKit
import Observation
import SwiftUI

/// The tables of a WNBA season.
enum WNBATable: String, CaseIterable, Hashable {
    case league = "League"
    case conference = "Conference"
    case playoffs = "Playoffs"
    case players = "Players"
}

/// Everything the app shows of the WNBA: the games by day and the pages, as any basketball league's
/// (`HoopsModel`), its standings and its playoffs. Its season runs from May to October: the rest of the
/// year, the season that ended is the one shown.
@MainActor @Observable
final class WNBAModel: HoopsModel {
    /// The latest season whose games count, by its year: the one being played, and from its end to the
    /// next one's first game, the one that ended.
    private(set) var statsSeason = 0
    private(set) var standings: WNBAStandings?
    private(set) var failedStandings = false
    /// The playoff games of the season's eight teams, by ESPN's id of the team: what its tree is made of.
    private(set) var playoffGames: [String: [ClubGame]]?
    private(set) var failedPlayoffs = false

    var table = WNBATable.league

    init() {
        super.init(sport: .wnba, league: .wnba)
    }

    override var scheduleSeason: Int { statsSeason == season ? 0 : statsSeason }

    // MARK: Scores

    /// The day ESPN reports for now and the game days of its season; between two seasons, those of the
    /// season that ended too, whose last day is the one shown.
    override func fetchCurrent() async {
        guard let board = await library.scoreboard(), !board.day.isEmpty else {
            if days.isEmpty { failedDays.insert("") }
            return
        }
        failedDays.remove("")
        season = board.seasonYear
        var playing = Set(board.days + [board.day])
        games[board.day] = board.games
        loadedAt[board.day] = Date()
        var landing = board.day
        // ESPN's day is ahead of today: the season is over, and its day is the first of the next one.
        let between = board.day > GameDay.key(DailyStore.today, plus: 1)
        var before: [String] = []
        if between, let last = await library.scoreboard(day: "\(board.seasonYear - 1)0601") {
            before = last.days
            landing = last.days.last { $0 <= DailyStore.today } ?? board.day
        }
        statsSeason = between || board.seasonType == 1 ? board.seasonYear - 1 : board.seasonYear
        // Every day from a season's first game to its last: the strip shows the days off too.
        func span(_ list: [String]) -> [String] {
            guard let first = list.min(), let last = list.max() else { return [] }
            return GameDay.range(from: first, to: last)
        }
        let all = span(before) + span(Array(playing))
        playing.formUnion(before)
        if days != all { days = all }
        gameDays = playing
        if currentDay != landing {
            let following = viewDay.isEmpty || viewDay == currentDay
            currentDay = landing
            if following { viewDay = landing }
        }
    }

    /// What keeps the scores fresh while the app is on screen.
    func refresh() async {
        if teams.isEmpty { await fetchTeams() }
        await fetchCurrent()
        if !currentDay.isEmpty { await load(currentDay) }
        if !viewDay.isEmpty, viewDay != currentDay { await load(viewDay) }
        if standings == nil { await fetchStandings() }
        await fetchHeadlines()
    }

    /// A team's page shows the games of the latest season that counts, which has to be known first.
    override func fetchTeam(_ id: String, force: Bool = false) async {
        if statsSeason == 0 { await fetchCurrent() }
        await super.fetchTeam(id, force: force)
    }

    // MARK: Standings and playoffs

    func fetchStandings(force: Bool = false) async {
        if statsSeason == 0 { await fetchCurrent() }
        guard statsSeason > 0 else {
            failedStandings = true
            return
        }
        if let table = await library.standings(season: scheduleSeason, force: force) {
            standings = table
            failedStandings = false
        } else if standings == nil {
            failedStandings = true
        }
    }

    /// The playoffs: the standings, for the teams, then the playoff games of those teams.
    func fetchPlayoffs(force: Bool = false) async {
        if standings == nil || force { await fetchStandings(force: force) }
        guard let standings else {
            failedPlayoffs = true
            return
        }
        // A season that is over never changes.
        let over = statsSeason < season
        if !force, playoffGames != nil, over { return }
        if let games = await shared.playoffGames(teams: WNBABracket.teams(standings), season: statsSeason, final: over && !force) {
            playoffGames = games
            failedPlayoffs = false
        } else if playoffGames == nil {
            failedPlayoffs = true
        }
    }

    // MARK: Two panes

    /// The page the second pane of a tab shows until one is picked there.
    func suggestion(_ tab: AppTab, favorites: [SearchResult]) -> Route? {
        switch tab {
        case .scores:
            guard let list = games[viewDay] else { return nil }
            return (list.first { $0.state == .live } ?? list.first).map { .wnba(.game($0.id)) }
        case .standings:
            let team = favorites.first { $0.kind == .team }?.target ?? standings?.league.first?.team.id
            return team.map { .wnba(.team($0)) }
        case .search:
            return nil
        }
    }
}
