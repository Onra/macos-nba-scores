import Foundation
import NBAKit

/// A league ESPN covers: where its data is, and where its videos are.
public struct League: Hashable, Sendable {
    /// ESPN's name of the sport and of the league: "football", "nfl".
    public let sport: String
    public let slug: String
    /// The league's handle on YouTube: "NFL".
    public let channel: String
    /// ESPN's number of the group of teams the app follows in a college league, whose teams are too many
    /// to be listed whole: the FBS in football (80), Division I in basketball (50). Nil for a league.
    public let group: Int?

    public init(sport: String, slug: String, channel: String, group: Int? = nil) {
        self.sport = sport
        self.slug = slug
        self.channel = channel
        self.group = group
    }

    public static let nfl = League(sport: "football", slug: "nfl", channel: "NFL")
    public static let mlb = League(sport: "baseball", slug: "mlb", channel: "MLB")
    public static let nhl = League(sport: "hockey", slug: "nhl", channel: "NHL")
    public static let wnba = League(sport: "basketball", slug: "wnba", channel: "WNBA")
    /// The Champions League, of European football: the only league here that is not American.
    public static let championsLeague = League(sport: "soccer", slug: "uefa.champions", channel: "")
    public static let collegeFootball = League(sport: "football", slug: "college-football", channel: "", group: 80)
    public static let collegeBasketball = League(sport: "basketball", slug: "mens-college-basketball", channel: "", group: 50)

    /// A college league: its teams are ranked by polls and play in conferences.
    public var college: Bool { group != nil }

    public var site: String { "https://site.api.espn.com/apis/site/v2/sports/\(sport)/\(slug)" }
    public var web: String { "https://site.web.api.espn.com/apis/common/v3/sports/\(sport)/\(slug)" }
    /// The standings, which live apart.
    public var standings: String { "https://site.api.espn.com/apis/v2/sports/\(sport)/\(slug)/standings" }
}

/// What the app asks ESPN the same way for every league: its teams, a team, a player, the news, the
/// search, a ranking of the players. Each league adds its own (its scores, its standings).
public struct LeagueLibrary: Sendable {
    static let day: TimeInterval = 86400

    public let league: League
    public let web: Web
    public let cache: DiskCache

    public init(_ league: League, web: Web = Web(), cache: DiskCache = DiskCache()) {
        self.league = league
        self.web = web
        self.cache = cache
    }

    /// The key of something kept: each league has its folder.
    public func key(_ name: String) -> String { "\(league.slug)/\(name)" }

    // MARK: Teams

    /// The teams of today, kept for 30 days.
    public func teams() async -> [TeamRef] {
        if let teams = cache.fresh([TeamRef].self, key("teams"), maxAge: 30 * LeagueLibrary.day) { return teams }
        // ESPN lists 50 teams unless asked for more, and a college league has hundreds.
        if let json = await web.optionalJSON(URL(string: "\(league.site)/teams\(league.college ? "?limit=1000" : "")")!, timeout: 15) {
            let teams = Teams.parse(json)
            if !teams.isEmpty {
                cache.save(teams, key("teams"))
                return teams
            }
        }
        return cache.load([TeamRef].self, key("teams"))?.value ?? []
    }

    /// A team's page, kept for 5 minutes; what was kept is the answer when ESPN can't be reached.
    /// `season`: the season of its games, by ESPN's number; 0 for the one ESPN takes for the current one.
    public func team(_ id: String, season: Int = 0, force: Bool = false) async -> ClubPage? {
        let key = key("team-\(id)-\(season)")
        let cached = cache.load(ClubPage.self, key)
        if !force, let cached, cached.age < 300 { return cached.value }
        let base = "\(league.site)/teams/\(id)"
        let year = season > 0 ? "&season=\(season)" : ""
        async let info = web.optionalJSON(URL(string: base)!)
        async let roster = web.optionalJSON(URL(string: "\(base)/roster")!)
        async let regular = web.optionalJSON(URL(string: "\(base)/schedule?seasontype=2\(year)")!)
        async let playoffs = web.optionalJSON(URL(string: "\(base)/schedule?seasontype=3\(year)")!)
        guard let info = await info, let regular = await regular else {
            _ = await (roster, playoffs)
            return cached?.value
        }
        let page = ClubPage(id: id, info: info, roster: await roster, schedules: [regular] + [await playoffs].compactMap { $0 })
        cache.save(page, key)
        return page
    }

    /// The playoff games of some teams in a season, by ESPN's id of the team. A season that is over
    /// (`final`) is kept for good; one being played, for five minutes.
    public func playoffGames(teams ids: [String], season: Int, final: Bool) async -> [String: [ClubGame]]? {
        let key = key("playoff-games-\(season)")
        let cached = cache.load([String: [ClubGame]].self, key)
        if let cached, final && !cached.value.isEmpty || cached.age < 300 { return cached.value }
        let found = await withTaskGroup(of: (String, [ClubGame]?).self) { group -> [String: [ClubGame]] in
            for id in ids {
                group.addTask {
                    let url = URL(string: "\(league.site)/teams/\(id)/schedule?seasontype=3&season=\(season)")!
                    return (id, await web.optionalJSON(url, timeout: 10).map { ClubPage.games($0, team: id) })
                }
            }
            var found: [String: [ClubGame]] = [:]
            for await (id, games) in group { if let games { found[id] = games } }
            return found
        }
        // Some of the schedules missing: what was kept is better than a tree with holes.
        guard found.count == ids.count else { return cached?.value }
        cache.save(found, key)
        return found
    }

    // MARK: Players

    /// A player's card, kept for 15 minutes.
    public func player(_ id: String, force: Bool = false) async -> AthleteCard? {
        let key = key("player-\(id)")
        let cached = cache.load(AthleteCard.self, key)
        if !force, let cached, cached.age < 900 { return cached.value }
        let base = "\(league.web)/athletes/\(id)"
        async let bio = web.optionalJSON(URL(string: base)!)
        async let overview = web.optionalJSON(URL(string: "\(base)/overview")!)
        async let stats = web.optionalJSON(URL(string: "\(base)/stats")!)
        async let gamelog = web.optionalJSON(URL(string: "\(base)/gamelog")!)
        async let contracts = contracts(id, known: cached?.value.salaries ?? [])
        guard let bio = await bio, bio["athlete"]["id"].exists else {
            _ = await (overview, stats, gamelog, contracts)
            return cached?.value
        }
        var player = AthleteCard(id: id, bio: bio, overview: await overview, stats: await stats, gamelog: await gamelog)
        player.salaries = await contracts
        cache.save(player, key)
        return player
    }

    /// The pay of each season under contract, the seasons to come too. ESPN has it for the NFL only (and
    /// for the NBA, which has its own card). A season gone by never changes: it comes from `known`.
    func contracts(_ id: String, known: [Salary]) async -> [Salary]? {
        guard league.slug == "nfl" else { return nil }
        let base = "https://sports.core.api.espn.com/v2/sports/\(league.sport)/leagues/\(league.slug)/athletes/\(id)"
        async let directory = teams()
        guard let index = await web.optionalJSON(URL(string: "\(base)/contracts?limit=50")!) else {
            _ = await directory
            return known.isEmpty ? nil : known
        }
        let refs: [(year: Int, url: URL)] = index["items"].array.compactMap { item in
            let ref = item["$ref"].text.replacingOccurrences(of: "http://", with: "https://")
            guard let year = ref.firstMatch(of: /\/contracts\/(\d+)/).flatMap({ Int($0.1) }), let url = URL(string: ref) else { return nil }
            return (year, url)
        }
        let current = PayClock.nfl().season
        let old = Dictionary(known.map { ($0.year, $0) }, uniquingKeysWith: { a, _ in a })
        let abbrs = Dictionary((await directory).map { ($0.id, $0.abbr) }, uniquingKeysWith: { a, _ in a })
        let web = web
        return await withTaskGroup(of: Salary?.self) { group in
            for ref in refs {
                group.addTask {
                    if ref.year < current, let salary = old[ref.year] { return salary }
                    guard let contract = await web.optionalJSON(ref.url) else { return old[ref.year] }
                    let team = contract["team"]["$ref"].text.firstMatch(of: /\/teams\/(\d+)/).map { String($0.1) } ?? ""
                    return Salary(year: ref.year, season: String(ref.year), team: abbrs[team] ?? "", teamID: team,
                                  amount: contract["salary"].int ?? 0, future: ref.year > current)
                }
            }
            var salaries: [Salary] = []
            for await salary in group { if let salary { salaries.append(salary) } }
            salaries.sort { $0.year < $1.year }
            // ESPN names no team for the far seasons of a contract: the team that signed it.
            for i in salaries.indices.dropFirst() where salaries[i].team.isEmpty && salaries[i].future {
                salaries[i].team = salaries[i - 1].team
            }
            return salaries.reversed()
        }
    }

    /// A ranking of the players, from one of ESPN's tables of athletes: kept for an hour for the season
    /// being played (`current`), for good for a past one.
    public func leaders(_ name: String, url: URL, current: Bool, parse: @Sendable (JSON) -> [Leader]) async -> [Leader]? {
        let key = key("leaders-\(name)")
        let cached = cache.load([Leader].self, key)
        if let cached, !current || cached.age < 3600 { return cached.value }
        guard let json = await web.optionalJSON(url, timeout: 10) else { return cached?.value }
        let leaders = parse(json)
        if !leaders.isEmpty { cache.save(leaders, key) }
        return leaders.isEmpty ? cached?.value : leaders
    }

    // MARK: News

    /// The news of the league, kept for 10 minutes.
    public func headlines() async -> [Article] {
        let cached = cache.load([Article].self, key("news-league"))
        if let cached, cached.age < 600 { return cached.value }
        guard let json = await web.optionalJSON(URL(string: "\(league.site)/news?limit=30")!, timeout: 10) else {
            return cached?.value ?? []
        }
        let articles = News.headlines(json)
        guard !articles.isEmpty else { return cached?.value ?? [] }
        cache.save(articles, key("news-league"))
        return articles
    }

    /// ESPN's news of a team, kept for 15 minutes.
    public func news(team id: String) async -> [Article] {
        let key = key("news-team-\(id)")
        let cached = cache.load([Article].self, key)
        if let cached, cached.age < 900 { return cached.value }
        guard let json = await web.optionalJSON(URL(string: "\(league.site)/news?team=\(id)&limit=15")!, timeout: 10) else {
            return cached?.value ?? []
        }
        let articles = News.espnList(json, teamID: id)
        guard !articles.isEmpty else { return cached?.value ?? [] }
        cache.save(articles, key)
        return articles
    }

    // MARK: Search

    /// The league's teams and players. Empty under two characters.
    public func search(_ query: String) async -> [SearchResult] {
        guard let url = LeagueSearch.url(query), let json = await web.optionalJSON(url, timeout: 8) else { return [] }
        return LeagueSearch.parse(json, league: league.slug)
    }

    // MARK: Videos

    /// A video of the league's channel on YouTube, found by searching the channel and picking among what
    /// it lists. One found is kept for good under `id`; one not found is looked for again next time.
    /// The page is asked for without cookies: in Europe YouTube sends a client that keeps them to a page
    /// that asks to consent to them.
    public func video(_ id: String, query: String, pick: @Sendable ([Video]) -> Video?) async -> URL? {
        var known = cache.load([String: String].self, key("highlights"))?.value ?? [:]
        if let video = known[id] { return Video(id: video).url }
        guard let url = YouTube.channelSearch(query, channel: league.channel),
              let data = try? await web.data(url, timeout: 10, cookies: false),
              let video = pick(YouTube.videos(html: String(decoding: data, as: UTF8.self))) else { return nil }
        known[id] = video.id
        cache.save(known, key("highlights"))
        return video.url
    }
}
