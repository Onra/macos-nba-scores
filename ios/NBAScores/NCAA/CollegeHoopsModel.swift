import HoopsKit
import LeagueKit
import NBAKit
import Observation
import SwiftUI
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

/// The tables of a college basketball season.
enum CollegeHoopsTable: String, CaseIterable, Hashable {
    case rankings = "Rankings"
    case conference = "Conference"
    case bracket = "Bracket"
    case players = "Players"
}

/// Everything the app shows of men's college basketball, Division I: the games by day, as the NBA's are
/// read; the polls and the conferences (`CollegeBoard`); the NCAA tournament; the pages.
@MainActor @Observable
final class CollegeHoopsModel: HoopsModel {
    /// The NCAA tournament on screen, and the season it closes, by the year it ends.
    private(set) var tournament: MarchMadness?
    private(set) var tournamentSeason = 0
    private(set) var failedTournament = false
    private var tournamentAt = Date.distantPast

    /// The table of the standings picked, once one is.
    var table: CollegeHoopsTable?
    /// The part of the tournament on screen: a region, or the Final Four.
    var region: String?

    private let board: CollegeBoard

    init() {
        board = CollegeBoard(sport: .cbb, shared: LeagueLibrary(HoopsLibrary.league))
        super.init(sport: .cbb, league: HoopsLibrary.league)
    }

    override var college: CollegeBoard? { board }

    // MARK: Scores

    /// The games of a day the scores list: those of the ranked teams, of a conference or of everyone,
    /// the favourite teams' first.
    override func listed(_ day: String) -> [Game]? {
        guard let list = games[day]?.filter({ board.shows($0, favorites: favoriteTeams) }) else { return nil }
        func favourite(_ game: Game) -> Bool { favoriteTeams.contains(game.away.team.id) || favoriteTeams.contains(game.home.team.id) }
        return list.filter(favourite) + list.filter { !favourite($0) }
    }

    /// The event the game belongs to, or its round of the tournament.
    override func note(of game: Game) -> String { MarchMadness.isGame(game) ? MarchMadness.round(of: game) : game.note }
    override func note(_ text: String) -> String { MarchMadness.isGame(text) ? MarchMadness.round(note: text) : text }

    /// The NBA's columns, without the plus-minus the colleges do not count.
    override var boxColumns: [String] { HoopsLibrary.columns }

    /// The two halves, then the overtimes.
    override func period(_ index: Int) -> String {
        index < 2 ? "H\(index + 1)" : index == 2 ? "OT" : "\(index - 1)OT"
    }

    override var whole: String { "Division I" }

    /// The day ESPN reports for now and the game days of the season.
    override func fetchCurrent() async {
        guard let board = await library.scoreboard(), !board.day.isEmpty else {
            if days.isEmpty { failedDays.insert("") }
            return
        }
        failedDays.remove("")
        season = board.seasonYear
        games[board.day] = board.games
        loadedAt[board.day] = Date()
        let playing = Set(board.days + [board.day])
        // Every day from the season's first game to its last: the strip shows the days off too.
        if let first = playing.min(), let last = playing.max() {
            let all = GameDay.range(from: first, to: last)
            if days != all { days = all }
        }
        gameDays = playing
        // Between two seasons ESPN's day is the first of the next one: the last day played is shown.
        var landing = board.day
        if board.day > GameDay.key(DailyStore.today, plus: 1), let last = playing.sorted().last(where: { $0 <= DailyStore.today }) { landing = last }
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
        if !viewDay.isEmpty, viewDay != currentDay { await load(viewDay) }
        await board.fetchPolls()
        await fetchHeadlines()
    }

    // MARK: The tournament

    /// The NCAA tournament: this season's once its teams are named, in the middle of March; until then,
    /// last season's.
    func fetchTournament(force: Bool = false) async {
        if season == 0 { await fetchCurrent() }
        guard season > 0 else {
            failedTournament = true
            return
        }
        if !force, tournament != nil, Date().timeIntervalSince(tournamentAt) < 300 { return }
        for year in [season, season - 1] where year < season || DailyStore.today >= "\(year)0310" {
            guard let games = await library.tournament(season: year) else { break }
            if games.isEmpty, year == season { continue }
            tournament = MarchMadness(games: games)
            tournamentSeason = year
            tournamentAt = Date()
            failedTournament = false
            return
        }
        if tournament == nil { failedTournament = true }
    }

    // MARK: Two panes

    /// The page the second pane of a tab shows until one is picked there.
    func suggestion(_ tab: AppTab, favorites: [SearchResult]) -> Route? {
        switch tab {
        case .scores:
            guard let list = listed(viewDay) else { return nil }
            return (list.first { $0.state == .live } ?? list.first).map { .cbb(.game($0.id)) }
        case .standings:
            let team = favorites.first { $0.kind == .team }?.target ?? board.poll?.ranks.first?.team.id
            return team.map { .cbb(.team($0)) }
        case .search:
            return nil
        }
    }
}
