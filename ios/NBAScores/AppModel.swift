import NBAKit
import Observation
import SwiftUI
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

/// The tables of a season.
enum Table: String, CaseIterable, Hashable {
    case season = "Season"
    case cup = "NBA Cup"
    case playoffs = "Playoffs"
    /// The players of the league, ranked on a figure.
    case players = "Players"

    /// The first season of the table, by the year it ends: ESPN's standings, the 2023-24 In-Season Tournament,
    /// the first season ESPN labels playoff rounds for.
    var firstSeason: Int {
        switch self {
        case .season, .players: Standings.firstSeason
        case .cup: CupData.firstSeason
        case .playoffs: PlayoffBracket.firstSeason
        }
    }
}

/// A table of a season, by the year it ends.
struct TableKey: Hashable {
    let table: Table
    let season: Int
}

/// A ranking of the players: the figure, and the season by the year it ends.
struct LeaderKey: Hashable {
    let stat: LeaderStat
    let season: Int
}

/// The voting of an award in a season, and whose page opened it (ESPN athlete id, or a coach's code).
struct AwardKey: Hashable {
    let kind: AwardKind
    let season: Int
    var me = ""
}

/// A college, by ESPN's id of its men's team when there is one, and by its name.
struct CollegeKey: Hashable {
    let id: String
    let name: String
}

/// A page pushed on a tab's stack.
enum Route: Hashable {
    case game(String)
    /// An article, read in the app.
    case article(Article)
    /// What stood out in the games of a day.
    case night(String)
    case player(String)
    /// A player known by his name only: a coach's playing career, a college's players.
    case playerNamed(String, URL?)
    /// A team's season, by the year it ends; 0 for the current one.
    case team(String, Int)
    case series(SeriesCard)
    /// The Cup or the playoffs of a season, from a title on a card.
    case bracket(TableKey)
    case award(AwardKey)
    /// A coach, by Basketball-Reference's code.
    case coach(String)
    /// Today's head coach of a team, by ESPN's id of the team: what the search knows of a coach.
    case teamCoach(String)
    case college(CollegeKey)
    /// Two players of a sport side by side.
    case compare(CompareKey)
    /// A page of the NFL.
    case nfl(NFLRoute)
    /// A page of Major League Baseball.
    case mlb(MLBRoute)
    /// A page of the NHL.
    case nhl(NHLRoute)
    /// A page of college football: the NFL's pages, on the colleges' data.
    case cfb(NFLRoute)
    case cbb(HoopsRoute)
    /// A page of the WNBA: the colleges' pages of basketball, on the league's data.
    case wnba(HoopsRoute)
    /// A page of the Champions League.
    case ucl(SoccerRoute)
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
    private(set) var brackets: [Int: PlayoffBracket] = [:]
    private(set) var failedTables: Set<TableKey> = []
    private var loadingTables: Set<TableKey> = []
    private(set) var coaches: [String: CoachPage] = [:]
    private(set) var failedCoaches: Set<String> = []
    private(set) var colleges: [CollegeKey: College] = [:]
    private(set) var failedColleges: Set<CollegeKey> = []
    private(set) var awards: [AwardKey: AwardPage] = [:]
    private(set) var failedAwards: Set<AwardKey> = []
    /// The news of the league, for the top of today's scores.
    private(set) var headlines: [Article] = []
    /// The articles that go with a game, by ESPN's id of the game.
    private(set) var articles: [String: [Article]] = [:]
    /// The articles whose text has been asked for, by their id.
    private var stories: [String: Article] = [:]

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

    // The sports
    /// The sports the user follows, in the order they are offered; none until they are first picked.
    private(set) var sports: [Sport] = []
    /// The sport on screen: the whole app is this sport's until another is picked.
    private(set) var sport = Sport.nba
    /// The settings are open.
    var showingSettings = false

    // What the user keeps, sport by sport: ESPN numbers the teams of each league from 1.
    private var kept: [Sport: [SearchResult]] = [:]
    private var searched: [Sport: [SearchResult]] = [:]
    var favorites: [SearchResult] { kept[sport] ?? [] }
    var recents: [SearchResult] { searched[sport] ?? [] }

    // Where the user is. It is kept here, and not by the views, because turning the open iPhone Duo
    // builds the views again: what they keep themselves is lost, and the page being read with it.
    var tab = AppTab.scores
    /// The pages of each tab, in the order they were opened. Each sport has its own, and finds them
    /// again when it comes back on screen.
    var stacks: [AppTab: [Route]] {
        get { sportStacks[sport, default: [:]] }
        set { sportStacks[sport] = newValue }
    }
    private var sportStacks: [Sport: [AppTab: [Route]]] = [:]
    /// The room the pages were last given, to tell a turn of the device from its launch.
    var pageWidth: CGFloat = 0
    /// Until when the window is taken to be settling, after its size changed.
    private var settlingUntil = Date.distantPast

    /// The window changed size: the iPhone Duo was opened, folded or turned.
    func windowChanged() {
        settlingUntil = Date().addingTimeInterval(2.5)
    }

    /// Sets the pages of a tab, as a stack of pages reports them or as a link asks for them.
    ///
    /// While the window changes size, the system empties the stacks it builds: opening the iPhone Duo on an
    /// article showed the game in its place, and turning it upright showed the scores. Pages that go while
    /// the window settles were not closed by the user: they are put back once it has settled.
    func setStack(_ tab: AppTab, _ pages: [Route]) {
        let before = stacks[tab, default: []]
        stacks[tab] = pages
        guard Date() < settlingUntil, pages.count < before.count, before.starts(with: pages) else { return }
        Task {
            try? await Task.sleep(for: .milliseconds(450))
            guard stacks[tab, default: []] == pages else { return }
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) { setStack(tab, before) }
        }
    }

    /// Opens a page after the one being read, for what is not a link of the stack: a link in an article's text.
    ///
    /// It goes on the tab's own stack, as every other page does. A page shown beside the stack (a destination
    /// of the article's own) stays on top of whatever is pushed after it: the award opened from the player's
    /// page went under that page.
    func push(_ route: Route) {
        setStack(tab, stacks[tab, default: []] + [route])
    }

    /// The figure the players are ranked on.
    var leaderStat = LeaderStat.points
    /// The rankings had so far.
    private(set) var leaders: [LeaderKey: [Leader]] = [:]
    private(set) var failedLeaders: Set<LeaderKey> = []

    /// The best players of a season on a figure. The season being played is asked for by no number, so that
    /// ESPN answers with what it has now.
    func fetchLeaders(_ stat: LeaderStat, season: Int, force: Bool = false) async {
        let key = LeaderKey(stat: stat, season: season)
        if !force, leaders[key] != nil { return }
        if let list = await library.leaders(stat, season: season >= latestSeason ? 0 : season) {
            leaders[key] = list
            failedLeaders.remove(key)
        } else if leaders[key] == nil {
            failedLeaders.insert(key)
        }
    }

    /// The table of the standings picked, once one is; until then, the one that fits the phase of the season.
    var standingsTable: Table?
    /// The season of the standings picked in the menu, once one is; until then, the latest.
    var standingsSeason: Int?

    /// No-spoiler mode: the results of the last three days stay hidden until they are asked for.
    var noSpoilers = false { didSet { defaults.set(noSpoilers, forKey: "noSpoilers") } }
    /// The games whose result was asked for, by ESPN's id; forgotten when the app is quit.
    private(set) var revealed: Set<String> = []

    /// The web page on screen: a recap video, a Wikipedia article.
    var web: WebPage?
    /// The game whose recap is being opened, by ESPN's id: its button turns while NBA.com is asked.
    private(set) var openingRecap: String?
    /// The NBA app did not open a link: no use asking NBA.com again before the app is next launched.
    private var noNBAApp = false

    /// The NFL's own data: this model keeps what the sports share (where the user is, what he keeps)
    /// and the NBA's, which came first.
    let nfl = NFLModel()
    let mlb = MLBModel()
    let nhl = NHLModel()
    let cfb = CollegeFootballModel()
    let cbb = CollegeHoopsModel()
    let wnba = WNBAModel()
    let ucl = SoccerModel()

    /// The model of a league that ESPN alone feeds; none for the NBA, whose data is here.
    func store(for sport: Sport) -> LeagueStore? {
        switch sport {
        case .nfl: nfl
        case .mlb: mlb
        case .nhl: nhl
        case .cfb: cfb
        case .cbb: cbb
        case .wnba: wnba
        case .ucl: ucl
        default: nil
        }
    }

    /// The model of the sport on screen, when it is such a league.
    var store: LeagueStore? { store(for: sport) }

    private let espn = ESPN()
    private let library = Library()
    private let defaults = UserDefaults.standard

    init() {
        for sport in Sport.allCases {
            kept[sport] = stored(AppModel.key("favorites", sport))
            searched[sport] = stored(AppModel.key("recents", sport))
            tellFavorites(sport)
        }
        noSpoilers = defaults.bool(forKey: "noSpoilers")
        sports = (defaults.string(forKey: "sports") ?? "").split(separator: ",").compactMap { Sport(rawValue: String($0)) }.filter(\.ready)
        sport = defaults.string(forKey: "sport").flatMap(Sport.init) ?? sports.first ?? .nba
        if !sports.isEmpty, !sports.contains(sport) { sport = sports[0] }
    }

    // MARK: Sports

    /// What a sport keeps is stored under its name; the NBA's, which came first, under none.
    private static func key(_ name: String, _ sport: Sport) -> String {
        sport == .nba ? name : "\(name).\(sport.rawValue)"
    }

    /// Follows these sports and no other. The one on screen stays if it is still followed.
    func follow(_ picked: Set<Sport>) {
        sports = Sport.allCases.filter { picked.contains($0) && $0.ready }
        defaults.set(sports.map(\.rawValue).joined(separator: ","), forKey: "sports")
        if let first = sports.first, !sports.contains(sport) { show(first) }
    }

    /// Turns the whole app to a sport, on the tab it is on: from the NBA's standings to the NFL's.
    /// The sport finds its pages where they were left.
    func show(_ other: Sport) {
        guard other != sport, other.ready else { return }
        query = ""
        sport = other
        defaults.set(other.rawValue, forKey: "sport")
    }

    // MARK: Spoilers

    /// How long a result is kept from who has not seen the game.
    static let spoilerAge: TimeInterval = 3 * 86400

    /// Whether the result of a game is to be hidden: in no-spoiler mode, a game that has tipped off in the
    /// last three days and whose result was not asked for.
    func spoils(_ id: String, date: Date?, state: Game.State) -> Bool {
        guard noSpoilers, state != .pre, !revealed.contains(id) else { return false }
        return date.map { $0.timeIntervalSinceNow > -AppModel.spoilerAge } ?? true
    }

    func spoils(_ game: Game) -> Bool {
        spoils(game.id, date: game.date, state: game.state)
    }

    func reveal(_ id: String) {
        revealed.insert(id)
    }

    // MARK: The night

    /// The night to tell of: today once a game of it is over, else the last day that had games.
    var nightDay: String? {
        guard !currentDay.isEmpty else { return nil }
        return NightRecap.day(today: currentDay, games: games[currentDay], days: gameDays.sorted())
    }

    /// What stood out in the games of a day, from the box scores had so far.
    func night(_ day: String) -> NightRecap? {
        games[day].map { NightRecap(games: $0, boxes: boxes) }
    }

    /// The games of a day and the box score of each one that is over: a finished game's never changes,
    /// so each is asked for once.
    func fetchNight(_ day: String) async {
        await load(day)
        let finished = (games[day] ?? []).filter { $0.state == .post && boxes[$0.id]?.state != .post }
        await withTaskGroup(of: Void.self) { group in
            for game in finished {
                group.addTask { await self.fetchBox(game.id) }
            }
        }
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

    /// The game a second pane shows before one is picked: of the day on screen, the first being played,
    /// else the first of the list, where the favourite teams' games come first.
    var suggestedGame: String? {
        guard let list = ordered(viewDay) else { return nil }
        return (list.first { $0.state == .live } ?? list.first)?.id
    }

    /// The team a second pane shows before one is picked: the first favourite one, else the one on top of
    /// the standings.
    var suggestedTeam: String? {
        favorites.first { $0.kind == .team }?.target
            ?? standings[latestSeason]?.conferences.sorted { $0.name < $1.name }.first?.teams.first?.team.id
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
        // The news come on their own: the scores do not wait for them.
        Task {
            let latest = await library.headlines()
            if !latest.isEmpty { headlines = latest }
        }
        await fetchCurrent()
        if !viewDay.isEmpty, !viewingCurrent { await load(viewDay) }
        // Last night's games, for how many the way to its summary says there were.
        if let night = nightDay, games[night] == nil { await load(night) }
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

    /// The recap of a game: its page in the NBA app when that is installed, where the recap is among the
    /// game's videos (the app opens no link to a video itself), else the video on NBA.com in a sheet.
    func openRecap(game id: String, date: Date?, away: String, home: String, video: URL) async {
        guard openingRecap == nil else { return }
        if !noNBAApp, let date, !away.isEmpty, !home.isEmpty {
            openingRecap = id
            let page = await library.nbaGamePage(day: GameDay.eastern(date), away: away, home: home)
            openingRecap = nil
            #if !os(macOS)
            if let page {
                if await UIApplication.shared.open(page, options: [.universalLinksOnly: true]) { return }
                noNBAApp = true
            }
            #else
            _ = page
            #endif
        }
        web = WebPage(url: video)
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

    func loaded(_ key: TableKey) -> Bool {
        switch key.table {
        case .season: standings[key.season] != nil
        case .cup: cups[key.season] != nil
        case .playoffs: brackets[key.season] != nil
        // The rankings are had one figure at a time: see `fetchLeaders`.
        case .players: true
        }
    }

    /// A table of a season. A past season's standings are final; the Cup and the playoffs keep what is over
    /// on disk and only ask for the days still to be played.
    func fetch(_ key: TableKey, force: Bool = false) async {
        guard key.season > 0, !loadingTables.contains(key) else { return }
        loadingTables.insert(key)
        defer { loadingTables.remove(key) }
        if currentDay.isEmpty { await fetchCurrent() }
        switch key.table {
        case .season:
            if !force, key.season < latestSeason, standings[key.season] != nil { return }
            if let result = try? await espn.standings(season: key.season) { standings[key.season] = result }
        case .cup:
            if let cup = await library.cup(season: key.season, today: currentDay) { cups[key.season] = cup }
        case .playoffs:
            if let bracket = await library.playoffs(season: key.season, today: currentDay) { brackets[key.season] = bracket }
        case .players:
            await fetchLeaders(leaderStat, season: key.season, force: force)
        }
        if loaded(key) { failedTables.remove(key) } else { failedTables.insert(key) }
    }

    // MARK: Articles

    /// The articles that go with a game: ESPN's own about it, then what ESPN and the two teams' blogs have
    /// written in the days around it. The teams' latest news says nothing of a game played long ago: only
    /// its own article shows then.
    func fetchArticles(game id: String) async {
        guard let box = boxes[id], box.teams.count == 2 else { return }
        let sides = box.teams.map(\.side.team)
        var others: [Article] = []
        if let date = box.date, abs(date.timeIntervalSinceNow) < 5 * 86400 {
            async let away = library.news(team: sides[0].id, abbr: sides[0].abbr)
            async let home = library.news(team: sides[1].id, abbr: sides[1].abbr)
            others = await away + home
        }
        let nicknames = Dictionary(sides.map { ($0.id, $0.nick) }, uniquingKeysWith: { a, _ in a })
        articles[id] = News.forGame(own: box.article, others: others, tipoff: box.date, nicknames: nicknames)
    }

    /// An article with its text, asked for when it did not come with it. nil when it can't be had.
    func story(_ article: Article) async -> Article? {
        if let known = stories[article.id] { return known }
        guard let full = await library.story(article) else { return nil }
        stories[article.id] = full
        return full
    }

    /// The team of one of ESPN's abbreviations, as its links write them: "bos", "gs".
    func team(abbr: String) -> TeamRef? {
        teamList.first { $0.abbr.caseInsensitiveCompare(abbr) == .orderedSame }
    }

    // MARK: Coaches, colleges, awards

    func fetchCoach(_ code: String, force: Bool = false) async {
        if seasonYear == 0 { await fetchCurrent() }
        if let page = await library.coach(code, season: seasonYear, force: force) {
            coaches[code] = page
            failedCoaches.remove(code)
        } else if coaches[code] == nil {
            failedCoaches.insert(code)
        }
    }

    /// Basketball-Reference's code of the head coach of a team today, from the team's page.
    func coachCode(team id: String) async -> String? {
        let key = TeamKey(id: id, season: 0)
        if teamPages[key] == nil { await fetchTeam(key) }
        return teamPages[key]?.coaches.last?.code
    }

    func fetchCollege(_ key: CollegeKey, force: Bool = false) async {
        if let college = await library.college(id: key.id, name: key.name, force: force) {
            colleges[key] = college
            failedColleges.remove(key)
        } else if colleges[key] == nil {
            failedColleges.insert(key)
        }
    }

    func fetchAward(_ key: AwardKey) async {
        // Whose page opened it does not change the voting.
        let plain = AwardKey(kind: key.kind, season: key.season)
        guard awards[plain] == nil else { return }
        if let page = await library.award(key.kind, season: key.season) {
            awards[plain] = page
            failedAwards.remove(plain)
        } else {
            failedAwards.insert(plain)
        }
    }

    /// ESPN's id of a player known by his name; nil when its search does not find him.
    func athlete(named name: String) async -> String? {
        let found = await library.search(name).filter { $0.kind == .player }
        let id = Awards.match(name, among: found)
        return id.isEmpty ? nil : id
    }

    // MARK: Teams

    func fetchTeams() async {
        guard teams.isEmpty else { return }
        teamList = await library.teams()
        teams = Dictionary(teamList.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
    }

    /// A team of the sport on screen, by ESPN's id.
    func teamRef(_ id: String) -> TeamRef? {
        store.map { $0.teams[id] } ?? teams[id]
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
        let sport = sport
        let store = store
        let local = store.map { Search.local(text, teams: $0.teamList, players: []) } ?? Search.local(text, teams: teamList, players: playerIndex)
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
            let remote = if let store { await store.search(text) } else { await library.search(text) }
            guard !Task.isCancelled, sport == self.sport else { return }
            results = Search.join(local: local, remote: remote)
            searching = false
        }
    }

    /// Today's players, for the search: once a day.
    func fetchPlayerIndex() async {
        // A league's search has no list of players to look in before ESPN answers: its teams are enough.
        if let store {
            if store.teamList.isEmpty { await store.fetchTeams() }
            return
        }
        guard playerIndex.isEmpty else { return }
        await fetchTeams()
        playerIndex = await library.playerIndex()
    }

    /// The players of a sport a word finds, for a comparison: the search of the sport, whichever sport is
    /// on screen, without its teams and its coaches.
    func findPlayers(_ text: String, sport: Sport) async -> [SearchResult] {
        let text = text.trimmingCharacters(in: .whitespaces)
        guard text.count >= 2 else { return [] }
        if let store = store(for: sport) { return await store.search(text).filter { $0.kind == .player } }
        if playerIndex.isEmpty {
            await fetchTeams()
            playerIndex = await library.playerIndex()
        }
        let local = Search.local(text, teams: [], players: playerIndex.filter { $0.kind == .player })
        return Search.join(local: local, remote: await library.search(text).filter { $0.kind == .player })
    }

    /// The players of a sport that are kept, then those lately searched: what a comparison offers before
    /// a word is typed.
    func knownPlayers(_ sport: Sport) -> [SearchResult] {
        var seen: Set<String> = []
        return ((kept[sport] ?? []) + (searched[sport] ?? [])).filter { $0.kind == .player && seen.insert($0.target).inserted }
    }

    func route(_ result: SearchResult) -> Route {
        if let store { return result.kind == .team ? store.route(team: result.target) : store.route(player: result.target) }
        return switch result.kind {
        case .team: .team(result.target, 0)
        case .player: .player(result.target)
        case .coach: .teamCoach(result.target)
        }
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
            kept[sport]?.remove(at: index)
        } else {
            kept[sport, default: []].append(item)
        }
        store(favorites, AppModel.key("favorites", sport))
        tellFavorites(sport)
    }

    /// A league's own model knows the teams kept: a college league lists their games whatever it shows.
    private func tellFavorites(_ sport: Sport) {
        store(for: sport)?.favoriteTeams = Set((kept[sport] ?? []).filter { $0.kind == .team }.map(\.target))
    }

    /// A result opened from the search goes to the top of the recent ones.
    func remember(_ result: SearchResult) {
        var list = recents
        list.removeAll { $0.kind == result.kind && $0.target == result.target }
        list.insert(result, at: 0)
        searched[sport] = Array(list.prefix(8))
        store(recents, AppModel.key("recents", sport))
    }

    func clearRecents() {
        searched[sport] = []
        store(recents, AppModel.key("recents", sport))
    }

    private func stored(_ key: String) -> [SearchResult] {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode([SearchResult].self, from: $0) } ?? []
    }

    private func store(_ items: [SearchResult], _ key: String) {
        defaults.set(try? JSONEncoder().encode(items), forKey: key)
    }
}
