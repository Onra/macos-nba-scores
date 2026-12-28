import LeagueKit
import NBAKit
import NHLKit
import Observation
import SwiftUI
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

/// The tables of an NHL season.
enum NHLTable: String, CaseIterable, Hashable {
    case division = "Division"
    case wildCard = "Wild Card"
    case playoffs = "Playoffs"
    /// The players of the league, ranked on a figure.
    case players = "Players"
}

/// A ranking of the players: the figure, and the season by the year it ends.
struct NHLLeaderKey: Hashable {
    let stat: NHLLeaderStat
    let season: Int
}

/// A page of the NHL pushed on a tab's stack.
enum NHLRoute: Hashable {
    case game(String)
    case team(String)
    case player(String)
    /// What stood out in the games of a day, by the day's key.
    case day(String)
}

/// Everything the app shows of the NHL: the games by day, the standings, the pages.
@MainActor @Observable
final class NHLModel: DailyStore {
    /// The latest season whose games count, by the year it ends: the one being played, and in summer the
    /// one that ended. Its standings, its rankings and its teams' games are the ones shown.
    private(set) var statsSeason = 0
    private(set) var games: [String: [NHLGame]] = [:]
    private var loadedAt: [String: Date] = [:]

    // Pages
    private(set) var boxes: [String: NHLBox] = [:]
    private(set) var failedBoxes: Set<String> = []
    private(set) var standings: [Int: NHLStandings] = [:]
    private(set) var failedStandings: Set<Int> = []
    /// The playoff games of a season's sixteen teams, by ESPN's id of the team: what its tree is made of.
    private(set) var playoffGames: [Int: [String: [ClubGame]]] = [:]
    private(set) var failedPlayoffs: Set<Int> = []
    private(set) var leaders: [NHLLeaderKey: [Leader]] = [:]
    private(set) var failedLeaders: Set<NHLLeaderKey> = []

    var standingsTable = NHLTable.division
    /// The season of the standings picked in the menu, once one is; until then, the latest.
    var standingsSeason: Int?
    /// The figure the players are ranked on.
    var leaderStat = NHLLeaderStat.points

    private let library = NHLLibrary()

    init() {
        super.init(sport: .nhl, league: .nhl)
    }

    override var scheduleSeason: Int { statsSeason == season ? 0 : statsSeason }

    // MARK: Scores

    var liveCount: Int { games[currentDay]?.liveCount ?? 0 }

    /// A game the scores already know, whatever its day.
    func game(_ id: String) -> NHLGame? {
        for list in games.values {
            if let game = list.first(where: { $0.id == id }) { return game }
        }
        return nil
    }

    /// The day ESPN reports for now and the game days of its season; in summer, the season that ended too.
    override func fetchCurrent() async {
        guard let board = await library.scoreboard(), !board.day.isEmpty else {
            if days.isEmpty { failedDays.insert("") }
            return
        }
        failedDays.remove("")
        season = board.season
        var playing = Set(board.days + [board.day])
        games[board.day] = board.games
        loadedAt[board.day] = Date()
        var landing = board.day
        // ESPN's day is ahead of today: the season is over, and its day is the first of the next one.
        let summer = board.day > GameDay.key(DailyStore.today, plus: 1)
        var before: [String] = []
        if summer, let last = await library.scoreboard(day: "\(board.season - 1)0601") {
            before = last.days
            landing = last.days.last { $0 <= DailyStore.today } ?? board.day
        }
        statsSeason = summer || board.seasonType == 1 ? board.season - 1 : board.season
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
        if !currentDay.isEmpty { await load(currentDay) }
        if !viewDay.isEmpty, viewDay != currentDay { await load(viewDay) }
        if standings[statsSeason] == nil { await fetchStandings(statsSeason) }
        await fetchHeadlines()
    }

    // MARK: The day

    /// The day to tell of: the one the scores open on once a game of it is over, else the one before.
    var recapDay: String? {
        guard !currentDay.isEmpty else { return nil }
        return NHLDayRecap.day(today: currentDay, games: games[currentDay], gameDays: gameDays.sorted())
    }

    /// What stood out in the games of a day, from the summaries had so far.
    func recap(_ day: String) -> NHLDayRecap? {
        games[day].map { NHLDayRecap(games: $0, boxes: boxes) }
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
        openingRecap = id
        let video = await library.highlights(game: id, away: away, home: home, date: date)
        openingRecap = nil
        let query = NHLHighlights.query(away: away.nick, home: home.nick, date: date)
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

    // MARK: Standings, playoffs and rankings

    /// What ESPN is asked for a season: nothing for the one being played, its year for another.
    private func asked(_ season: Int) -> Int { season == self.season ? 0 : season }

    /// The standings of a season, by the year it ends.
    func fetchStandings(_ season: Int, force: Bool = false) async {
        guard season > 0 else { return }
        if let table = await library.standings(season: asked(season), force: force) {
            standings[season] = table
            failedStandings.remove(season)
        } else if standings[season] == nil {
            failedStandings.insert(season)
        }
    }

    /// The playoffs of a season: its standings, for the teams, then the playoff games of those teams.
    func fetchPlayoffs(_ season: Int, force: Bool = false) async {
        guard season > 0 else { return }
        if standings[season] == nil || force { await fetchStandings(season, force: force) }
        guard let table = standings[season] else { return }
        if !force, playoffGames[season] != nil, season < statsSeason { return }
        if let games = await shared.playoffGames(teams: NHLBracket.teams(table), season: season, final: season < statsSeason && !force) {
            playoffGames[season] = games
            failedPlayoffs.remove(season)
        } else if playoffGames[season] == nil {
            failedPlayoffs.insert(season)
        }
    }

    /// The best players of a season on a figure.
    func fetchLeaders(_ stat: NHLLeaderStat, season: Int, force: Bool = false) async {
        guard season > 0 else { return }
        let key = NHLLeaderKey(stat: stat, season: season)
        if !force, leaders[key] != nil { return }
        if let list = await library.leaders(stat, season: asked(season)) {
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
            return (list.first { $0.game.state == .live } ?? list.first).map { .nhl(.game($0.id)) }
        case .standings:
            let team = favorites.first { $0.kind == .team }?.target
                ?? standings[statsSeason]?.conferences.first?.seeded.first?.teams.first?.team.id
            return team.map { .nhl(.team($0)) }
        case .search:
            return nil
        }
    }
}
