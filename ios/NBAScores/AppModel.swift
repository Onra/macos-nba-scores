import NBAKit
import Observation
import SwiftUI

/// A page pushed on a tab's stack.
enum Route: Hashable {
    case game(String)
    case player(String)
    /// A team's season, by the year it ends; 0 for the current one.
    case team(String, Int)
}

/// A team's season, by the year it ends; 0 for the current one.
struct TeamKey: Hashable {
    let id: String
    let season: Int
}

/// A web page shown in a sheet.
struct WebPage: Identifiable {
    let url: URL
    var id: URL { url }
}

/// Everything the app shows: the games by day, the box scores, the pages, and what the user keeps.
@MainActor @Observable
final class AppModel {
    // Scores
    /// The days with a game, as ESPN's calendar has them.
    private(set) var gameDays: Set<String> = []
    /// Every calendar day from the first game day to the last.
    private(set) var days: [String] = []
    /// The day ESPN reports for now.
    private(set) var currentDay = ""
    /// The day the scores show.
    var viewDay = ""
    private(set) var seasonType = 0
    /// ESPN's current season, by the year it ends.
    private(set) var seasonYear = 0
    private(set) var games: [String: [Game]] = [:]
    private(set) var failedDays: Set<String> = []
    private(set) var cups: [Int: CupData] = [:]
    private var loadingCup = false

    // Pages
    private(set) var boxes: [String: BoxScore] = [:]
    private(set) var failedBoxes: Set<String> = []
    private(set) var players: [String: PlayerCard] = [:]
    private(set) var failedPlayers: Set<String> = []
    private(set) var teamPages: [TeamKey: TeamPage] = [:]
    private(set) var failedTeams: Set<TeamKey> = []
    private(set) var standings: [Int: Standings] = [:]
    private(set) var failedStandings: Set<Int> = []

    /// The 30 teams of today, by ESPN id.
    private(set) var teams: [String: TeamRef] = [:]
    private var teamList: [TeamRef] = []

    // Search
    var query = "" { didSet { if query != oldValue { runSearch() } } }
    private(set) var results: [SearchResult] = []
    private(set) var searching = false
    /// Goes up each time the search tab is picked: the field then takes the keyboard.
    var searchFocus = 0
    private var playerIndex: [SearchResult] = []
    private var searchTask: Task<Void, Never>?

    // What the user keeps
    private(set) var favorites: [SearchResult] = []
    private(set) var recents: [SearchResult] = []

    /// The recap video on screen.
    var web: WebPage?

    private let espn = ESPN()
    private let library = Library()
    private let defaults = UserDefaults.standard

    init() {
        favorites = stored("favorites")
        recents = stored("recents")
    }

    // MARK: Scores

    var liveCount: Int { games[currentDay]?.liveCount ?? 0 }
    var viewingCurrent: Bool { viewDay == currentDay }

    /// Until this season's first game, the latest season is the one before.
    var latestSeason: Int { seasonYear == 0 ? 0 : seasonType >= 2 ? seasonYear : seasonYear - 1 }

    /// A game the scores already know, whatever its day: what a game's page shows while its box score loads.
    func game(_ id: String) -> Game? {
        for list in games.values {
            if let game = list.first(where: { $0.id == id }) { return game }
        }
        return nil
    }

    /// The games of a day, those of the favourite teams first.
    func ordered(_ day: String) -> [Game]? {
        guard let list = games[day] else { return nil }
        let pinned = list.filter(isFavorite)
        return pinned.isEmpty ? list : pinned + list.filter { !isFavorite($0) }
    }

    func isFavorite(_ game: Game) -> Bool {
        isFavorite(team: game.away.team.id) || isFavorite(team: game.home.team.id)
    }

    /// "East A" for a game of the Cup's group play, once the groups are known.
    func cupGroup(of game: Game) -> String? {
        guard game.cup == .group, let groups = cups[seasonYear]?.teamGroup,
              let group = groups[game.home.team.nick] ?? groups[game.away.team.nick] else { return nil }
        return group.replacingOccurrences(of: " Group", with: "")
    }

    func fetchCurrent() async {
        do {
            let board = try await espn.scoreboard()
            guard !board.day.isEmpty else { return }
            gameDays.formUnion(board.days + [board.day])
            let known = gameDays.sorted()
            if let first = known.first, let last = known.last, days.first != first || days.last != last {
                days = GameDay.range(from: first, to: last)
            }
            // The scores follow the day rollover unless the user has gone to another day.
            let following = currentDay.isEmpty || viewDay == currentDay
            currentDay = board.day
            if board.seasonType > 0 { seasonType = board.seasonType }
            if board.seasonYear > 0 { seasonYear = board.seasonYear }
            if following { viewDay = board.day }
            games[board.day] = board.games
            failedDays.remove(board.day)
            needCup(for: board.games)
        } catch {
            if games[currentDay] == nil { failedDays.insert(currentDay.isEmpty ? viewDay : currentDay) }
        }
    }

    /// The games of a day. A finished day never changes: what is known of it is the answer, unless `force`.
    func load(_ day: String, force: Bool = false) async {
        if day.isEmpty || day == currentDay || currentDay.isEmpty { return await fetchCurrent() }
        if !force, games[day]?.allFinal == true { return }
        do {
            let list = try await espn.scoreboard(day: day).games
            games[day] = list
            failedDays.remove(day)
            needCup(for: list)
        } catch {
            if games[day] == nil { failedDays.insert(day) }
        }
    }

    /// Today for the live count, and the day on screen when it is another one.
    func refresh() async {
        await fetchCurrent()
        if !viewDay.isEmpty, !viewingCurrent { await load(viewDay) }
    }

    /// This season's Cup groups, for the group names on the game cards: asked for once a group game shows up.
    private func needCup(for games: [Game]) {
        let season = seasonYear
        guard season > 0, cups[season] == nil, !loadingCup, games.contains(where: { $0.cup == .group }) else { return }
        loadingCup = true
        Task {
            if let cup = await library.cup(season: season, today: currentDay) { cups[season] = cup }
            loadingCup = false
        }
    }

    func go(to day: String) {
        guard !day.isEmpty, day != viewDay else { return }
        viewDay = day
    }

    // MARK: Pages

    func fetchBox(_ id: String, force: Bool = false) async {
        if !force, boxes[id]?.state == .post { return }
        do {
            boxes[id] = try await espn.boxScore(game: id)
            failedBoxes.remove(id)
        } catch {
            if boxes[id] == nil { failedBoxes.insert(id) }
        }
    }

    func fetchPlayer(_ id: String, force: Bool = false) async {
        if let card = await library.player(id, force: force) {
            players[id] = card
            failedPlayers.remove(id)
        } else if players[id] == nil {
            failedPlayers.insert(id)
        }
    }

    /// The season being played is the current one, however it is asked for.
    func teamKey(_ id: String, season: Int) -> TeamKey {
        TeamKey(id: id, season: seasonYear > 0 && season >= seasonYear ? 0 : season)
    }

    func fetchTeam(_ key: TeamKey, force: Bool = false) async {
        if let page = await library.team(key.id, season: key.season, force: force) {
            teamPages[key] = page
            failedTeams.remove(key)
        } else if teamPages[key] == nil {
            failedTeams.insert(key)
        }
    }

    func fetchStandings(_ season: Int, force: Bool = false) async {
        guard season > 0 else { return }
        // A past season is final.
        if !force, season < latestSeason, standings[season] != nil { return }
        if let result = try? await espn.standings(season: season) {
            standings[season] = result
            failedStandings.remove(season)
        } else if standings[season] == nil {
            failedStandings.insert(season)
        }
    }

    // MARK: Teams

    func fetchTeams() async {
        guard teams.isEmpty else { return }
        teamList = await library.teams()
        teams = Dictionary(teamList.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
    }

    func colors(team id: String) -> TeamColors {
        TeamColors(teams[id]) ?? .neutral
    }

    // MARK: Search

    /// What is already known answers at once; ESPN's search, 0.3 s after the last key, adds the rest
    /// under it (retired players, old franchise names).
    private func runSearch() {
        searchTask?.cancel()
        let text = query.trimmingCharacters(in: .whitespaces)
        let local = Search.local(text, teams: teamList, players: playerIndex)
        guard text.count >= 2 else {
            results = []
            searching = false
            return
        }
        results = local
        searching = true
        searchTask = Task {
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            let remote = await library.search(text)
            guard !Task.isCancelled else { return }
            results = Search.join(local: local, remote: remote)
            searching = false
        }
    }

    /// Today's players, for the search: once a day.
    func fetchPlayerIndex() async {
        guard playerIndex.isEmpty else { return }
        await fetchTeams()
        playerIndex = await library.playerIndex()
    }

    func route(_ result: SearchResult) -> Route {
        result.kind == .team ? .team(result.target, 0) : .player(result.target)
    }

    // MARK: Favourites and recent searches

    func isFavorite(team id: String) -> Bool {
        favorites.contains { $0.kind == .team && $0.target == id }
    }

    func isFavorite(player id: String) -> Bool {
        favorites.contains { $0.kind == .player && $0.target == id }
    }

    func toggleFavorite(_ item: SearchResult) {
        if let index = favorites.firstIndex(where: { $0.kind == item.kind && $0.target == item.target }) {
            favorites.remove(at: index)
        } else {
            favorites.append(item)
        }
        store(favorites, "favorites")
    }

    /// A result opened from the search goes to the top of the recent ones.
    func remember(_ result: SearchResult) {
        recents.removeAll { $0.kind == result.kind && $0.target == result.target }
        recents.insert(result, at: 0)
        recents = Array(recents.prefix(8))
        store(recents, "recents")
    }

    func clearRecents() {
        recents = []
        store(recents, "recents")
    }

    private func stored(_ key: String) -> [SearchResult] {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode([SearchResult].self, from: $0) } ?? []
    }

    private func store(_ items: [SearchResult], _ key: String) {
        defaults.set(try? JSONEncoder().encode(items), forKey: key)
    }
}
