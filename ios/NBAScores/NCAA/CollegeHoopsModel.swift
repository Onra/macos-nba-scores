import CollegeKit
import LeagueKit
import NBAKit
import Observation
import SwiftUI
import UIKit

/// The tables of a college basketball season.
enum CollegeHoopsTable: String, CaseIterable, Hashable {
    case rankings = "Rankings"
    case conference = "Conference"
    case bracket = "Bracket"
    case players = "Players"
}

/// A page of college basketball pushed on a tab's stack.
enum CollegeHoopsRoute: Hashable {
    case game(String)
    case team(String)
    case player(String)
}

/// Everything the app shows of men's college basketball, Division I: the games by day, as the NBA's are
/// read; the polls and the conferences (`CollegeBoard`); the NCAA tournament; the pages.
@MainActor @Observable
final class CollegeHoopsModel: DailyStore {
    private(set) var games: [String: [Game]] = [:]
    private var loadedAt: [String: Date] = [:]

    // Pages
    private(set) var boxes: [String: BoxScore] = [:]
    private(set) var failedBoxes: Set<String> = []
    private(set) var leaders: [LeaderStat: [Leader]] = [:]
    private(set) var failedLeaders: Set<LeaderStat> = []
    /// The NCAA tournament on screen, and the season it closes, by the year it ends.
    private(set) var tournament: MarchMadness?
    private(set) var tournamentSeason = 0
    private(set) var failedTournament = false
    private var tournamentAt = Date.distantPast

    /// The table of the standings picked, once one is.
    var table: CollegeHoopsTable?
    /// The figure the players are ranked on.
    var leaderStat = LeaderStat.points
    /// The part of the tournament on screen: a region, or the Final Four.
    var region: String?

    private let board: CollegeBoard
    private let library = HoopsLibrary()

    init() {
        board = CollegeBoard(sport: .cbb, shared: LeagueLibrary(HoopsLibrary.league))
        super.init(sport: .cbb, league: HoopsLibrary.league)
    }

    override var college: CollegeBoard? { board }

    // MARK: Scores

    /// The games of a day the scores list: those of the ranked teams, of a conference or of everyone,
    /// the favourite teams' first.
    func listed(_ day: String) -> [Game]? {
        guard let list = games[day]?.filter({ board.shows($0, favorites: favoriteTeams) }) else { return nil }
        func favourite(_ game: Game) -> Bool { favoriteTeams.contains(game.away.team.id) || favoriteTeams.contains(game.home.team.id) }
        return list.filter(favourite) + list.filter { !favourite($0) }
    }

    var liveCount: Int { listed(currentDay)?.liveCount ?? 0 }

    /// A game the scores already know, whatever its day.
    func game(_ id: String) -> Game? {
        for list in games.values {
            if let game = list.first(where: { $0.id == id }) { return game }
        }
        return nil
    }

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

    /// The games of a day. A day that is over is asked for once; the others again after a minute, or at
    /// once when `force` is set.
    override func load(_ day: String, force: Bool = false) async {
        guard GameDay.isKey(day) else { return }
        if !force, let list = games[day] {
            if list.allFinal { return }
            if let at = loadedAt[day], Date().timeIntervalSince(at) < 60 { return }
        }
        if let board = await library.scoreboard(day: day) {
            games[day] = board.games
            loadedAt[day] = Date()
            failedDays.remove(day)
        } else if games[day] == nil {
            failedDays.insert(day)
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

    // MARK: Games

    func fetchBox(_ id: String, force: Bool = false) async {
        // A finished game's summary never changes.
        if !force, boxes[id]?.state == .post { return }
        if let box = await library.box(game: id) {
            boxes[id] = box
            failedBoxes.remove(id)
        } else if boxes[id] == nil {
            failedBoxes.insert(id)
        }
    }

    /// ESPN's own article about a game, then what the news of its two teams say around it.
    func fetchArticles(game id: String) async {
        guard let box = boxes[id], box.teams.count == 2 else { return }
        let sides = box.teams.map(\.side.team)
        var others: [Article] = []
        if let date = box.date, abs(date.timeIntervalSinceNow) < 5 * 86400 {
            async let away = shared.news(team: sides[0].id)
            async let home = shared.news(team: sides[1].id)
            others = await away + home
        }
        let nicknames = Dictionary(sides.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })
        articles[id] = News.forGame(own: box.article, others: others, tipoff: box.date, nicknames: nicknames)
    }

    /// The colleges have no channel of their own for their highlights: YouTube's search finds them.
    override func openRecap(_ id: String) async {
        let sides = boxes[id]?.teams.map(\.side.team) ?? game(id).map { [$0.away.team, $0.home.team] } ?? []
        guard sides.count == 2, let date = boxes[id]?.date ?? game(id)?.date else { return }
        let when = date.formatted(.dateTime.month(.wide).year().locale(Locale(identifier: "en_US")))
        if let url = YouTube.search("\(sides[0].fullName) vs \(sides[1].fullName) highlights \(when)") { await UIApplication.shared.open(url) }
    }

    // MARK: Rankings and the tournament

    /// The best players of the season on a figure.
    func fetchLeaders(_ stat: LeaderStat, force: Bool = false) async {
        if !force, leaders[stat] != nil { return }
        if teams.isEmpty { await fetchTeams() }
        if let list = await library.leaders(stat, teams: Set(teams.keys)) {
            leaders[stat] = list
            failedLeaders.remove(stat)
        } else if leaders[stat] == nil {
            failedLeaders.insert(stat)
        }
    }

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
