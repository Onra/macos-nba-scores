import LeagueKit
import NBAKit
import Observation
import SoccerKit
import SwiftUI
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

/// A page of the Champions League pushed on a tab's stack.
enum SoccerRoute: Hashable {
    case match(String)
    case team(String)
    case player(String)
}

/// The tables of a season of the Champions League.
enum SoccerTable: String, CaseIterable, Hashable {
    case league = "League phase"
    case knockout = "Knockout"
    case scorers = "Scorers"
}

/// Everything the app shows of the Champions League: its matches by day, a match in full, the table of
/// the league phase, the knockout rounds, the scorers, a club and a player. A season runs from September
/// to the end of May, and its days of matches are few: the scores go from one to the next.
@MainActor @Observable
final class SoccerModel: DailyStore {
    /// The first season of the league phase, which replaced the groups: the tables go back to it.
    static let firstSeason = 2024

    let library = SoccerLibrary()

    /// The matches of each day, by ESPN's day.
    private(set) var matches: [String: [Match]] = [:]
    private var loadedAt: [String: Date] = [:]
    /// Every match of a season, by the year it starts.
    private(set) var seasons: [Int: [Match]] = [:]
    private(set) var failedSeasons: Set<Int> = []
    private(set) var tables: [Int: [TableLine]] = [:]
    private(set) var failedTables: Set<Int> = []
    private(set) var scorers: [String: [Leader]] = [:]
    private(set) var failedScorers: Set<String> = []
    private(set) var details: [String: MatchDetail] = [:]
    private(set) var failedDetails: Set<String> = []
    private(set) var squads: [String: Squad] = [:]
    private(set) var failedSquads: Set<String> = []
    private(set) var cards: [String: SoccerPlayer] = [:]
    private(set) var failedCards: Set<String> = []
    /// FotMob's portraits of the players ESPN has none of, by ESPN's id.
    private(set) var portraits: [String: URL] = [:]
    private var askedPortraits: Set<String> = []

    var table = SoccerTable.league
    var scorerStat = ScorerStat.goals
    /// The season the tables show; none for the one being played.
    var tableSeason: Int?
    var shownSeason: Int { tableSeason ?? season }

    init() {
        super.init(sport: .ucl, league: .championsLeague)
    }

    override var sparse: Bool { true }

    /// "2026-27", from the year a season starts.
    static func label(_ season: Int) -> String { Season.label(season + 1) }

    // MARK: Scores

    var liveCount: Int { matches[currentDay]?.filter(\.live).count ?? 0 }

    /// A match the scores already know, whatever its day.
    func match(_ id: String) -> Match? {
        for list in matches.values {
            if let match = list.first(where: { $0.id == id }) { return match }
        }
        return seasons[season]?.first { $0.id == id }
    }

    /// The season being played and its days of matches. In summer, before the next one has a match,
    /// the season that ended is the one shown.
    override func fetchCurrent() async {
        guard let board = await library.board(), board.season > 0 else {
            if days.isEmpty { failedDays.insert("") }
            return
        }
        var year = board.season
        var list = await library.season(year, final: false)
        if list == nil || list?.isEmpty == true, let before = await library.season(year - 1, final: true) {
            year -= 1
            list = before
        }
        guard let list, !list.isEmpty else {
            if days.isEmpty { failedDays.insert("") }
            return
        }
        failedDays.remove("")
        season = year
        seasons[year] = merged(list)
        let byDay = Dictionary(grouping: seasons[year] ?? list, by: \.day)
        // What the season knows of a day is shown until the day itself is asked for.
        for (day, known) in byDay where matches[day] == nil { matches[day] = known }
        if !board.day.isEmpty, byDay[board.day] != nil {
            matches[board.day] = board.matches
            loadedAt[board.day] = Date()
        }
        let playing = byDay.keys.filter { !$0.isEmpty }.sorted()
        if days != playing { days = playing }
        gameDays = Set(playing)
        // Today when it has matches, else the last day that had some; before the first, the first.
        let landing = playing.last { $0 <= DailyStore.today } ?? playing.first ?? ""
        if currentDay != landing {
            let following = viewDay.isEmpty || viewDay == currentDay
            currentDay = landing
            if following { viewDay = landing }
        }
    }

    /// The matches of a season with what the days asked since know of them, which is fresher.
    private func merged(_ list: [Match]) -> [Match] {
        var fresh: [String: Match] = [:]
        for (day, known) in matches where loadedAt[day] != nil {
            for match in known { fresh[match.id] = match }
        }
        return list.map { fresh[$0.id] ?? $0 }
    }

    /// The matches of a day. A day that is over is asked for once; the others again after a minute, or at
    /// once when `force` is set.
    override func load(_ day: String, force: Bool = false) async {
        guard GameDay.isKey(day) else { return }
        if !force, let list = matches[day], !list.isEmpty {
            if list.allSatisfy(\.over) { return }
            if let at = loadedAt[day], Date().timeIntervalSince(at) < 60 { return }
        }
        if let board = await library.board(day) {
            matches[day] = board.matches
            loadedAt[day] = Date()
            failedDays.remove(day)
            if let list = seasons[season] { seasons[season] = merged(list) }
        } else if matches[day] == nil {
            failedDays.insert(day)
        }
    }

    /// What keeps the scores fresh while the app is on screen.
    func refresh() async {
        if teams.isEmpty { await fetchTeams() }
        await fetchCurrent()
        if !currentDay.isEmpty { await load(currentDay) }
        if !viewDay.isEmpty, viewDay != currentDay { await load(viewDay) }
        if tables[season] == nil { await fetchTable(season) }
        await fetchHeadlines()
    }

    // MARK: A match

    func fetchDetail(_ id: String, force: Bool = false) async {
        // A match that is over never changes.
        if !force, details[id]?.match.over == true { return }
        if let detail = await library.match(id) {
            details[id] = detail
            failedDetails.remove(id)
        } else if details[id] == nil {
            failedDetails.insert(id)
        }
    }

    /// ESPN's own report of a match, then what the news of its two clubs say around it.
    func fetchArticles(match id: String) async {
        guard let detail = details[id] else { return }
        let sides = [detail.match.home.team, detail.match.away.team]
        var others: [Article] = []
        if let date = detail.match.date, abs(date.timeIntervalSinceNow) < 5 * 86400 {
            async let home = shared.news(team: sides[0].id)
            async let away = shared.news(team: sides[1].id)
            others = await home + away
        }
        let names = Dictionary(sides.map { ($0.id, $0.shortName ?? $0.name) }, uniquingKeysWith: { a, _ in a })
        articles[id] = News.forGame(own: detail.article, others: others, tipoff: detail.match.date, nicknames: names)
    }

    /// The highlights of a match: YouTube's search finds them.
    override func openRecap(_ id: String) async {
        guard let match = details[id]?.match ?? match(id), let date = match.date else { return }
        let when = date.formatted(.dateTime.month(.wide).year().locale(Locale(identifier: "en_US")))
        if let url = YouTube.search("\(match.home.team.name) vs \(match.away.team.name) Champions League highlights \(when)") {
            await UIApplication.shared.open(url)
        }
    }

    // MARK: Tables

    /// Every match of a season: what its knockout rounds and a club's matches are made of.
    func fetchSeason(_ year: Int, force: Bool = false) async {
        if season == 0 { await fetchCurrent() }
        guard year > 0 else { return }
        if !force, seasons[year] != nil, year < season { return }
        if let list = await library.season(year, final: year < season, force: force) {
            seasons[year] = year == season ? merged(list) : list
            failedSeasons.remove(year)
        } else if seasons[year] == nil {
            failedSeasons.insert(year)
        }
    }

    func fetchTable(_ year: Int, force: Bool = false) async {
        if season == 0 { await fetchCurrent() }
        guard year > 0 else { return }
        if !force, tables[year] != nil, year < season { return }
        if let lines = await library.table(season: year, current: year == season, force: force) {
            tables[year] = lines
            failedTables.remove(year)
        } else if tables[year] == nil {
            failedTables.insert(year)
        }
    }

    static func key(_ stat: ScorerStat, _ year: Int) -> String { "\(stat.rawValue)-\(year)" }

    func fetchScorers(_ stat: ScorerStat, _ year: Int, force: Bool = false) async {
        if season == 0 { await fetchCurrent() }
        guard year > 0 else { return }
        let key = SoccerModel.key(stat, year)
        if !force, scorers[key] != nil { return }
        if let list = await library.scorers(stat, season: year, current: year == season) {
            scorers[key] = list
            failedScorers.remove(key)
        } else if scorers[key] == nil {
            failedScorers.insert(key)
        }
    }

    // MARK: Clubs and players

    func fetchSquad(_ id: String, force: Bool = false) async {
        if season == 0 { await fetchCurrent() }
        async let table: Void = fetchTable(season)
        if let squad = await library.squad(id, force: force) {
            squads[id] = squad
            failedSquads.remove(id)
        } else if squads[id] == nil {
            failedSquads.insert(id)
        }
        await table
    }

    func fetchCard(_ id: String, force: Bool = false) async {
        if season == 0 { await fetchCurrent() }
        if !force, cards[id] != nil { return }
        if let card = await library.player(id, season: season, force: force) {
            cards[id] = card
            failedCards.remove(id)
        } else if cards[id] == nil {
            failedCards.insert(id)
        }
    }

    /// A portrait for a player ESPN has none of: asked once a run, the answer is kept on disk.
    func fetchPortrait(_ id: String, name: String, club: String) async {
        guard !id.isEmpty, !name.isEmpty, askedPortraits.insert(id).inserted else { return }
        if let url = await library.portrait(athlete: id, name: name, club: club) { portraits[id] = url }
    }

    override func search(_ text: String) async -> [SearchResult] {
        if teamList.isEmpty { await fetchTeams() }
        return await library.search(text, clubs: teamList)
    }

    // MARK: Two panes

    /// The page the second pane of a tab shows until one is picked there.
    func suggestion(_ tab: AppTab, favorites: [SearchResult]) -> Route? {
        switch tab {
        case .scores:
            guard let list = matches[viewDay] else { return nil }
            return (list.first(where: \.live) ?? list.first).map { .ucl(.match($0.id)) }
        case .standings:
            let team = favorites.first { $0.kind == .team }?.target ?? tables[shownSeason]?.first?.team.id
            return team.map { .ucl(.team($0)) }
        case .search:
            return nil
        }
    }
}

extension Match {
    /// The match as the app's cards of a game read one: its state, its kick-off, what its status says.
    var game: Game {
        func side(_ from: MatchSide) -> Side {
            var side = Side()
            side.team.id = from.team.id
            side.team.abbr = from.team.abbr
            side.team.name = from.team.shortName ?? from.team.name
            side.team.fullName = from.team.name
            side.team.logo = from.team.logo
            side.score = from.score
            side.record = from.record
            side.winner = from.winner
            return side
        }
        var game = Game()
        game.id = id
        game.date = date ?? .distantPast
        game.timeValid = timeValid && date != nil
        game.state = Game.State(rawValue: state) ?? .pre
        game.statusName = statusName
        game.detail = detail
        game.home = side(home)
        game.away = side(away)
        game.venue = venue
        return game
    }
}
