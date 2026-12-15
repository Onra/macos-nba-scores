import NBAKit
import NFLKit
import Observation
import SwiftUI

/// A page of the NFL pushed on a tab's stack.
enum NFLRoute: Hashable {
    case game(String)
    case team(String)
    case player(String)
}

/// Everything the app shows of the NFL: the games by week, the standings, the pages.
@MainActor @Observable
final class NFLModel {
    // Scores
    /// The weeks of the season: preseason, regular season, playoffs.
    private(set) var weeks: [NFLWeek] = []
    /// The week being played, by its id.
    private(set) var currentWeek = ""
    /// The week the scores show.
    var viewWeek = ""
    /// The season being played, by the year it starts.
    private(set) var season = 0
    private(set) var games: [String: [NFLGame]] = [:]
    /// The teams that rest, week by week.
    private(set) var byes: [String: [TeamRef]] = [:]
    private(set) var failedWeeks: Set<String> = []
    private var loadedAt: [String: Date] = [:]

    // Pages
    private(set) var boxes: [String: NFLBox] = [:]
    private(set) var failedBoxes: Set<String> = []
    /// The news of the league, for the top of this week's scores.
    private(set) var headlines: [Article] = []
    /// The articles that go with a game, by ESPN's id of the game.
    private(set) var articles: [String: [Article]] = [:]
    private(set) var standings: [Int: NFLStandings] = [:]
    private(set) var failedStandings: Set<Int> = []
    /// The 32 teams of today, by ESPN id.
    private(set) var teams: [String: TeamRef] = [:]

    private let library = NFLLibrary()

    // MARK: Scores

    var liveCount: Int { games[currentWeek]?.liveCount ?? 0 }
    var viewingCurrent: Bool { viewWeek == currentWeek }

    func week(_ id: String) -> NFLWeek? { weeks.first { $0.id == id } }

    /// A game the scores already know, whatever its week.
    func game(_ id: String) -> NFLGame? {
        for list in games.values {
            if let game = list.first(where: { $0.id == id }) { return game }
        }
        return nil
    }

    /// The division of each team, once the standings are had: what marks a division game.
    var divisions: [String: String] { standings[season]?.divisions ?? [:] }

    /// The week being played and the calendar of the season.
    func fetchCurrent() async {
        guard let board = await library.scoreboard() else {
            if weeks.isEmpty { failedWeeks.insert("") }
            return
        }
        failedWeeks.remove("")
        season = board.season
        if !board.weeks.isEmpty { weeks = board.weeks }
        // Between two weeks ESPN still answers with the one that ended: the calendar knows better.
        let now = weeks.current()?.id ?? board.weekID
        let answered = board.weekID
        games[answered] = board.games
        byes[answered] = board.byes
        loadedAt[answered] = Date()
        if currentWeek != now {
            let following = viewWeek.isEmpty || viewWeek == currentWeek
            currentWeek = now
            if following { viewWeek = now }
        }
    }

    /// The games of a week. A week that is over is asked for once; the others again after a minute,
    /// or at once when `force` is set.
    func load(_ id: String, force: Bool = false) async {
        guard let week = week(id) else { return }
        if !force, let list = games[id] {
            if list.allFinal { return }
            if let at = loadedAt[id], Date().timeIntervalSince(at) < 60 { return }
        }
        if let board = await library.scoreboard(week: week) {
            games[id] = board.games
            byes[id] = board.byes
            loadedAt[id] = Date()
            failedWeeks.remove(id)
        } else if games[id] == nil {
            failedWeeks.insert(id)
        }
    }

    /// What keeps the scores fresh while the app is on screen.
    func refresh() async {
        if teams.isEmpty { await fetchTeams() }
        await fetchCurrent()
        if !viewWeek.isEmpty, viewWeek != currentWeek { await load(viewWeek) }
        if standings[season] == nil { await fetchStandings(season) }
        await fetchHeadlines()
    }

    func go(to week: String) {
        guard weeks.contains(where: { $0.id == week }) else { return }
        viewWeek = week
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
        guard let box = boxes[id] else { return }
        let sides = [box.away.team, box.home.team]
        var others: [Article] = []
        if let date = box.date, abs(date.timeIntervalSinceNow) < 5 * 86400 {
            async let away = library.news(team: sides[0].id)
            async let home = library.news(team: sides[1].id)
            others = await away + home
        }
        let nicknames = Dictionary(sides.map { ($0.id, $0.nick) }, uniquingKeysWith: { a, _ in a })
        articles[id] = News.forGame(own: box.article, others: others, tipoff: box.date, nicknames: nicknames)
    }

    func fetchHeadlines() async {
        let list = await library.headlines()
        if !list.isEmpty { headlines = list }
    }

    // MARK: Teams and standings

    func fetchTeams() async {
        let list = await library.teams()
        if !list.isEmpty { teams = Dictionary(list.map { ($0.id, $0) }) { first, _ in first } }
    }

    func colors(team id: String) -> TeamColors {
        TeamColors(teams[id]) ?? .neutral
    }

    /// The standings of a season, by the year it starts.
    func fetchStandings(_ season: Int, force: Bool = false) async {
        guard season > 0 else { return }
        if let table = await library.standings(season: season == self.season ? 0 : season, force: force) {
            standings[season] = table
            failedStandings.remove(season)
        } else if standings[season] == nil {
            failedStandings.insert(season)
        }
    }

    // MARK: Two panes

    /// The page the second pane of a tab shows until one is picked there.
    func suggestion(_ tab: AppTab, favorites: [SearchResult]) -> Route? {
        switch tab {
        case .scores:
            guard let list = games[viewWeek] else { return nil }
            return (list.first { $0.game.state == .live } ?? list.first).map { .nfl(.game($0.id)) }
        case .standings:
            let team = favorites.first { $0.kind == .team }?.target
                ?? standings[season]?.conferences.first?.seeds.first?.team.id
            return team.map { .nfl(.team($0)) }
        case .search:
            return nil
        }
    }
}
