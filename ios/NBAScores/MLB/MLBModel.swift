import LeagueKit
import MLBKit
import NBAKit
import Observation
import SwiftUI
import UIKit

/// The tables of an MLB season.
enum MLBTable: String, CaseIterable, Hashable {
    case division = "Division"
    case wildCard = "Wild Card"
    case playoffs = "Playoffs"
    /// The players of the league, ranked on a figure.
    case players = "Players"
}

/// A ranking of the players: the figure, and the season by the year it is played in.
struct MLBLeaderKey: Hashable {
    let stat: MLBLeaderStat
    let season: Int
}

/// Everything the app shows of Major League Baseball: the games by day, the standings, the pages.
@MainActor @Observable
final class MLBModel: LeagueStore {
    // Scores
    /// Every day of the seasons on screen: the one ESPN takes for the current one, and in winter the
    /// one that ended before it.
    private(set) var days: [String] = []
    /// Those of them with a game.
    private(set) var gameDays: Set<String> = []
    /// The day the scores open on: the one ESPN reports for now during a season; in winter, when that
    /// is the first day of the next spring, the last day that had games.
    private(set) var currentDay = ""
    /// The day the scores show.
    var viewDay = ""
    /// The season ESPN takes for the current one, by the year it is played in.
    private(set) var season = 0
    /// The latest season whose games count: the one being played, and until the next one's opening day
    /// the one that ended. Its standings, its rankings and its teams' games are the ones shown.
    private(set) var statsSeason = 0
    private(set) var games: [String: [MLBGame]] = [:]
    private(set) var failedDays: Set<String> = []
    private var loadedAt: [String: Date] = [:]

    // Pages
    private(set) var boxes: [String: MLBBox] = [:]
    private(set) var failedBoxes: Set<String> = []
    private(set) var standings: [Int: MLBStandings] = [:]
    private(set) var failedStandings: Set<Int> = []
    /// The playoff games of a season's twelve seeds, by ESPN's id of the team: what its tree is made of.
    private(set) var playoffGames: [Int: [String: [ClubGame]]] = [:]
    private(set) var failedPlayoffs: Set<Int> = []
    private(set) var leaders: [MLBLeaderKey: [Leader]] = [:]
    private(set) var failedLeaders: Set<MLBLeaderKey> = []

    var standingsTable = MLBTable.division
    /// The season of the standings picked in the menu, once one is; until then, the latest.
    var standingsSeason: Int?
    /// The figure the players are ranked on.
    var leaderStat = MLBLeaderStat.homeRuns

    private let library = MLBLibrary()

    init() {
        super.init(sport: .mlb, league: .mlb)
    }

    override var scheduleSeason: Int { statsSeason }

    // MARK: Scores

    var liveCount: Int { games[currentDay]?.liveCount ?? 0 }
    var viewingCurrent: Bool { viewDay == currentDay }

    /// Today by the East Coast's clock, as ESPN names its days.
    static var today: String { GameDay.eastern(Date()) }

    /// A game the scores already know, whatever its day.
    func game(_ id: String) -> MLBGame? {
        for list in games.values {
            if let game = list.first(where: { $0.id == id }) { return game }
        }
        return nil
    }

    /// The day ESPN reports for now and the calendar of its season; in winter, the season that ended too.
    func fetchCurrent() async {
        guard let board = await library.scoreboard(), !board.day.isEmpty else {
            if days.isEmpty { failedDays.insert("") }
            return
        }
        failedDays.remove("")
        season = board.season
        var all = board.days, playing = board.gameDays
        games[board.day] = board.games
        loadedAt[board.day] = Date()
        var landing = board.day
        // ESPN's day is ahead of today: the season is over, and its day is the first of next spring.
        let winter = board.day > GameDay.key(MLBModel.today, plus: 1)
        if winter, let last = await library.scoreboard(day: "\(board.season - 1)1001") {
            all = last.days + all
            playing.formUnion(last.gameDays)
            landing = playing.sorted().last { $0 <= MLBModel.today } ?? board.day
        }
        statsSeason = winter || board.seasonType == 1 ? board.season - 1 : board.season
        if days != all { days = all }
        gameDays = playing
        if currentDay != landing {
            let following = viewDay.isEmpty || viewDay == currentDay
            currentDay = landing
            if following { viewDay = landing }
        }
    }

    /// The games of a day. A day that is over is asked for once; the others again after a minute, or at
    /// once when `force` is set.
    func load(_ day: String, force: Bool = false) async {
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
        if !currentDay.isEmpty { await load(currentDay) }
        if !viewDay.isEmpty, viewDay != currentDay { await load(viewDay) }
        if standings[statsSeason] == nil { await fetchStandings(statsSeason) }
        await fetchHeadlines()
    }

    func go(to day: String) {
        guard days.contains(day), day != viewDay else { return }
        viewDay = day
    }

    // MARK: The day

    /// The day to tell of: the one the scores open on once a game of it is over, else the one before.
    var recapDay: String? {
        guard !currentDay.isEmpty else { return nil }
        return MLBDayRecap.day(today: currentDay, games: games[currentDay], gameDays: gameDays.sorted())
    }

    /// What stood out in the games of a day, from the summaries had so far.
    func recap(_ day: String) -> MLBDayRecap? {
        games[day].map { MLBDayRecap(games: $0, boxes: boxes) }
    }

    /// The games of a day and the summary of each one that is over.
    func fetchRecap(_ day: String) async {
        await load(day)
        let finished = (games[day] ?? []).filter { $0.game.state == .post && boxes[$0.id]?.state != .post }
        await withTaskGroup(of: Void.self) { group in
            for game in finished {
                group.addTask { await self.fetchBox(game.id) }
            }
        }
    }

    // MARK: Recap

    /// Opens the highlights of a game that is over: the league's own video on YouTube (in YouTube's app
    /// when it is there), and when it can't be found, YouTube's search for it.
    override func openRecap(_ id: String) async {
        guard openingRecap == nil else { return }
        let box = boxes[id], listed = game(id)
        guard let away = listed?.game.away.team ?? box?.away.team, let home = listed?.game.home.team ?? box?.home.team,
              let date = listed?.game.date ?? box?.date else { return }
        let season = listed?.season ?? box?.season ?? statsSeason
        openingRecap = id
        let video = await library.highlights(game: id, away: away, home: home, date: date, season: season)
        openingRecap = nil
        let query = MLBHighlights.query(away: away.nick, home: home.nick, date: date, season: season)
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "probe") { Probe.write("recap of \(id): \(video?.absoluteString ?? "not found, search for \(query)")") }
        #endif
        if let url = video ?? YouTube.search(query) { await UIApplication.shared.open(url) }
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
            async let away = shared.news(team: sides[0].id)
            async let home = shared.news(team: sides[1].id)
            others = await away + home
        }
        let nicknames = Dictionary(sides.map { ($0.id, $0.nick) }, uniquingKeysWith: { a, _ in a })
        articles[id] = News.forGame(own: box.article, others: others, tipoff: box.date, nicknames: nicknames)
    }

    /// A team's page shows the games of the latest season that counts, which has to be known first.
    override func fetchTeam(_ id: String, force: Bool = false) async {
        if statsSeason == 0 { await fetchCurrent() }
        await super.fetchTeam(id, force: force)
    }

    // MARK: Standings and rankings

    /// The standings of a season, by the year it is played in.
    func fetchStandings(_ season: Int, force: Bool = false) async {
        guard season > 0 else { return }
        if let table = await library.standings(season: season, force: force) {
            standings[season] = table
            failedStandings.remove(season)
        } else if standings[season] == nil {
            failedStandings.insert(season)
        }
    }

    /// The playoffs of a season: its standings, for the seeds, then the playoff games of the seeded teams.
    func fetchPlayoffs(_ season: Int, force: Bool = false) async {
        guard season > 0 else { return }
        if standings[season] == nil || force { await fetchStandings(season, force: force) }
        guard let table = standings[season] else { return }
        if !force, playoffGames[season] != nil, season < statsSeason { return }
        let over = season < self.season || season < statsSeason
        if let games = await shared.playoffGames(teams: MLBBracket.teams(table), season: season, final: over && !force) {
            playoffGames[season] = games
            failedPlayoffs.remove(season)
        } else if playoffGames[season] == nil {
            failedPlayoffs.insert(season)
        }
    }

    /// The best players of a season on a figure.
    func fetchLeaders(_ stat: MLBLeaderStat, season: Int, force: Bool = false) async {
        guard season > 0 else { return }
        let key = MLBLeaderKey(stat: stat, season: season)
        if !force, leaders[key] != nil { return }
        if let list = await library.leaders(stat, season: season, current: season >= statsSeason) {
            leaders[key] = list
            failedLeaders.remove(key)
        } else if leaders[key] == nil {
            failedLeaders.insert(key)
        }
    }

    // MARK: Two panes

    /// The page the second pane of a tab shows until one is picked there.
    func suggestion(_ tab: AppTab, favorites: [SearchResult]) -> Route? {
        switch tab {
        case .scores:
            guard let list = games[viewDay] else { return nil }
            return (list.first { $0.game.state == .live } ?? list.first).map { .mlb(.game($0.id)) }
        case .standings:
            let team = favorites.first { $0.kind == .team }?.target
                ?? standings[statsSeason]?.leagues.first?.leaders.first?.team.id
            return team.map { .mlb(.team($0)) }
        case .search:
            return nil
        }
    }
}
