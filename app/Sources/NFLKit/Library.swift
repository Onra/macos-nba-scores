import Foundation
import NBAKit

/// Everything the app asks ESPN about the NFL, with what is kept of the answers.
public struct NFLLibrary: Sendable {
    static let day: TimeInterval = 86400

    let web: Web
    let cache: DiskCache

    public init(web: Web = Web(), cache: DiskCache = DiskCache()) {
        self.web = web
        self.cache = cache
    }

    // MARK: Scores

    /// The games of a week; of the week being played when none is given.
    public func scoreboard(week: NFLWeek? = nil) async -> NFLScoreboard? {
        guard let json = await web.optionalJSON(NFLAPI.scoreboardURL(week: week), timeout: 10) else { return nil }
        return NFLScoreboard(json)
    }

    /// A game in full: asked for each time, as it changes while the game is played.
    public func box(game: String) async -> NFLBox? {
        guard let json = await web.optionalJSON(NFLAPI.summaryURL(game: game), timeout: 10) else { return nil }
        let box = NFLBox(json)
        return box.id.isEmpty ? nil : box
    }

    /// The league's video of a game's highlights on YouTube, once the game is over. A video found is
    /// kept for good; one not found yet is looked for again next time.
    /// `round`: the round of a playoff game, nil for a game of the regular season.
    public func highlights(game id: String, away: Team, home: Team, season: Int, week: Int, round: String?) async -> URL? {
        var known = cache.load([String: String].self, "nfl/highlights")?.value ?? [:]
        if let video = known[id] { return Video(id: video).url }
        let query = Highlights.query(away: away.fullName, home: home.fullName, season: season, week: week, round: round)
        guard let url = Highlights.channelSearch(query), let data = try? await web.data(url, timeout: 10, cookies: false) else { return nil }
        let videos = Highlights.videos(html: String(decoding: data, as: UTF8.self))
        guard let video = Highlights.pick(videos, away: away.nick, home: home.nick, season: season, week: week, round: round) else { return nil }
        known[id] = video.id
        cache.save(known, "nfl/highlights")
        return video.url
    }

    // MARK: News

    /// The news of the league, kept for 10 minutes.
    public func headlines() async -> [Article] {
        let cached = cache.load([Article].self, "nfl/news-league")
        if let cached, cached.age < 600 { return cached.value }
        guard let json = await web.optionalJSON(URL(string: "\(NFLAPI.site)/news?limit=30")!, timeout: 10) else {
            return cached?.value ?? []
        }
        let articles = News.headlines(json)
        guard !articles.isEmpty else { return cached?.value ?? [] }
        cache.save(articles, "nfl/news-league")
        return articles
    }

    /// ESPN's news of a team, kept for 15 minutes.
    public func news(team id: String) async -> [Article] {
        let key = "nfl/news-team-\(id)"
        let cached = cache.load([Article].self, key)
        if let cached, cached.age < 900 { return cached.value }
        guard let json = await web.optionalJSON(URL(string: "\(NFLAPI.site)/news?team=\(id)&limit=15")!, timeout: 10) else {
            return cached?.value ?? []
        }
        let articles = News.espnList(json, teamID: id)
        guard !articles.isEmpty else { return cached?.value ?? [] }
        cache.save(articles, key)
        return articles
    }

    /// The playoffs of a season, round by round: the wild cards, the divisional round, the conference
    /// championships, the Super Bowl. A round not played yet comes with no game, or with games whose
    /// teams are still to be known.
    public func playoffs(season: Int) async -> [NFLRound]? {
        let boards = await withTaskGroup(of: (Int, NFLScoreboard?).self) { group -> [Int: NFLScoreboard] in
            for number in 1...5 {
                group.addTask {
                    let week = NFLWeek(season: season, type: 3, number: number)
                    return (number, await scoreboard(week: week))
                }
            }
            var boards: [Int: NFLScoreboard] = [:]
            for await (number, board) in group { boards[number] = board }
            return boards
        }
        guard !boards.isEmpty else { return nil }
        return NFLRound.rounds(boards)
    }

    // MARK: Teams

    /// The 32 teams of today, kept for 30 days.
    public func teams() async -> [TeamRef] {
        if let teams = cache.fresh([TeamRef].self, "nfl/teams", maxAge: 30 * NFLLibrary.day) { return teams }
        if let json = await web.optionalJSON(URL(string: "\(NFLAPI.site)/teams")!) {
            let teams = Teams.parse(json)
            if !teams.isEmpty {
                cache.save(teams, "nfl/teams")
                return teams
            }
        }
        return cache.load([TeamRef].self, "nfl/teams")?.value ?? []
    }

    /// A team's page, kept for 5 minutes; what was kept is the answer when ESPN can't be reached.
    public func team(_ id: String, force: Bool = false) async -> NFLTeamPage? {
        let key = "nfl/team-\(id)"
        let cached = cache.load(NFLTeamPage.self, key)
        if !force, let cached, cached.age < 300 { return cached.value }
        let base = "\(NFLAPI.site)/teams/\(id)"
        async let info = web.optionalJSON(URL(string: base)!)
        async let roster = web.optionalJSON(URL(string: "\(base)/roster")!)
        async let regular = web.optionalJSON(URL(string: "\(base)/schedule?seasontype=2")!)
        async let playoffs = web.optionalJSON(URL(string: "\(base)/schedule?seasontype=3")!)
        guard let info = await info, let regular = await regular else {
            _ = await (roster, playoffs)
            return cached?.value
        }
        let page = NFLTeamPage(id: id, info: info, roster: await roster, schedules: [regular] + [await playoffs].compactMap { $0 })
        cache.save(page, key)
        return page
    }

    // MARK: Players

    /// A player's card, kept for 15 minutes.
    public func player(_ id: String, force: Bool = false) async -> NFLPlayer? {
        let key = "nfl/player-\(id)"
        let cached = cache.load(NFLPlayer.self, key)
        if !force, let cached, cached.age < 900 { return cached.value }
        let base = "\(NFLAPI.web)/athletes/\(id)"
        async let bio = web.optionalJSON(URL(string: base)!)
        async let overview = web.optionalJSON(URL(string: "\(base)/overview")!)
        async let stats = web.optionalJSON(URL(string: "\(base)/stats")!)
        async let gamelog = web.optionalJSON(URL(string: "\(base)/gamelog")!)
        guard let bio = await bio, bio["athlete"]["id"].exists else {
            _ = await (overview, stats, gamelog)
            return cached?.value
        }
        let player = NFLPlayer(id: id, bio: bio, overview: await overview, stats: await stats, gamelog: await gamelog)
        cache.save(player, key)
        return player
    }

    /// The best players of a season on a figure (the year it starts; 0 for the one being played): kept
    /// for an hour for the season being played, for good for a past one.
    public func leaders(_ stat: NFLLeaderStat, season: Int = 0) async -> [Leader]? {
        let key = "nfl/leaders-\(stat.rawValue)-\(season)"
        let cached = cache.load([Leader].self, key)
        if let cached, season > 0 || cached.age < 3600 { return cached.value }
        guard let json = await web.optionalJSON(stat.url(season: season), timeout: 10) else { return cached?.value }
        let leaders = stat.parse(json)
        if !leaders.isEmpty { cache.save(leaders, key) }
        return leaders.isEmpty ? cached?.value : leaders
    }

    // MARK: Search

    /// NFL teams and players. Empty under two characters.
    public func search(_ query: String) async -> [SearchResult] {
        guard let url = NFLSearch.url(query), let json = await web.optionalJSON(url, timeout: 8) else { return [] }
        return NFLSearch.parse(json)
    }

    // MARK: Standings

    /// The standings of a season (the year it starts; 0 for the one being played), kept for 5 minutes;
    /// what was kept is the answer when ESPN can't be reached.
    public func standings(season: Int = 0, force: Bool = false) async -> NFLStandings? {
        let key = "nfl/standings-\(season)"
        let cached = cache.load(NFLStandings.self, key)
        if !force, let cached, cached.age < 300 { return cached.value }
        if let json = await web.optionalJSON(NFLAPI.standingsURL(season: season > 0 ? season : nil)) {
            let standings = NFLStandings(json)
            if !standings.isEmpty {
                cache.save(standings, key)
                return standings
            }
        }
        return cached?.value
    }
}
