import Foundation
import LeagueKit
import NBAKit

/// The Champions League, from ESPN: its matches, a match in full, the table of its league phase, its
/// scorers, its clubs and its players. Its news and its list of clubs are asked as any league's (`shared`).
public struct SoccerLibrary: Sendable {
    public static let league = League.championsLeague

    public let shared: LeagueLibrary
    var web: Web { shared.web }
    var cache: DiskCache { shared.cache }
    var league: League { shared.league }

    public init(web: Web = Web(), cache: DiskCache = DiskCache()) {
        shared = LeagueLibrary(SoccerLibrary.league, web: web, cache: cache)
    }

    // MARK: Matches

    /// The matches of a day ("20261209") or of a month ("202612"); with neither, those of the day ESPN
    /// takes for today, which between two days of matches is the last one played.
    public func board(_ dates: String? = nil) async -> MatchBoard? {
        let url = URL(string: "\(league.site)/scoreboard" + (dates.map { "?dates=\($0)&limit=200" } ?? ""))!
        return await web.optionalJSON(url, timeout: 15).map { MatchBoard($0) }
    }

    /// The months a season is played in, from September to June. `season`: the year it starts.
    static func months(_ season: Int) -> [String] {
        (9...12).map { String(format: "%d%02d", season, $0) } + (1...6).map { String(format: "%d%02d", season + 1, $0) }
    }

    /// Every match of a season, from the league phase to the final: ESPN's scoreboard gives a month at a
    /// time. A season that is over (`final`) is kept for good; one being played, for an hour.
    public func season(_ season: Int, final: Bool, force: Bool = false) async -> [Match]? {
        let key = shared.key("matches-\(season)")
        let cached = cache.load([Match].self, key)
        if !force, let cached, !cached.value.isEmpty, final || cached.age < 3600 { return cached.value }
        let boards = await withTaskGroup(of: MatchBoard?.self) { group -> [MatchBoard?] in
            for month in SoccerLibrary.months(season) { group.addTask { await board(month) } }
            var boards: [MatchBoard?] = []
            for await board in group { boards.append(board) }
            return boards
        }
        // A month missing would leave holes in the season.
        guard !boards.contains(where: { $0 == nil }) else { return cached?.value }
        let matches = boards.flatMap { $0?.matches ?? [] }.sorted { ($0.date ?? .distantFuture, $0.id) < ($1.date ?? .distantFuture, $1.id) }
        guard !matches.isEmpty else { return cached?.value }
        cache.save(matches, key)
        return matches
    }

    /// A match in full: asked for each time, as it changes while it is played.
    public func match(_ id: String) async -> MatchDetail? {
        guard let json = await web.optionalJSON(URL(string: "\(league.site)/summary?event=\(id)")!, timeout: 12) else { return nil }
        let detail = MatchDetail(json)
        return detail.match.home.team.id.isEmpty ? nil : detail
    }

    // MARK: Tables

    /// The table of the league phase of a season, kept for five minutes while it is played.
    public func table(season: Int, current: Bool, force: Bool = false) async -> [TableLine]? {
        let key = shared.key("table-\(season)")
        let cached = cache.load([TableLine].self, key)
        if !force, let cached, !cached.value.isEmpty, cached.age < (current ? 300 : 30 * 86400) { return cached.value }
        guard let json = await web.optionalJSON(URL(string: "\(league.standings)?season=\(season)")!, timeout: 12) else { return cached?.value }
        let lines = Table.parse(json)
        guard !lines.isEmpty else { return cached?.value }
        cache.save(lines, key)
        return lines
    }

    /// The best scorers or passers of a season.
    public func scorers(_ stat: ScorerStat, season: Int, current: Bool) async -> [Leader]? {
        let url = URL(string: "\(league.site)/statistics?season=\(season)")!
        return await shared.leaders("\(stat.rawValue)-\(season)", url: url, current: current) { Scorers.parse($0, stat: stat) }
    }

    // MARK: Clubs and players

    /// A club and its players, kept for an hour.
    public func squad(_ id: String, force: Bool = false) async -> Squad? {
        let key = shared.key("squad-\(id)")
        let cached = cache.load(Squad.self, key)
        if !force, let cached, cached.age < 3600 { return cached.value }
        async let info = web.optionalJSON(URL(string: "\(league.site)/teams/\(id)")!)
        async let roster = web.optionalJSON(URL(string: "\(league.site)/teams/\(id)/roster")!)
        guard let info = await info, info["team"]["id"].exists else {
            _ = await roster
            return cached?.value
        }
        let squad = Squad(id: id, info: info, roster: await roster)
        cache.save(squad, key)
        return squad
    }

    /// A player's card with his matches of a season of the Champions League, kept for 15 minutes.
    public func player(_ id: String, season: Int, force: Bool = false) async -> SoccerPlayer? {
        let key = shared.key("player-\(id)-\(season)")
        let cached = cache.load(SoccerPlayer.self, key)
        if !force, let cached, cached.age < 900 { return cached.value }
        let base = "\(league.web)/athletes/\(id)"
        guard let bio = await web.optionalJSON(URL(string: base)!), bio["athlete"]["id"].exists else { return cached?.value }
        // ESPN gives the matches of his domestic league unless his club and this league are both named.
        let team = bio["athlete"]["team"]["id"].text
        let gamelog = team.isEmpty ? nil : await web.optionalJSON(URL(string: "\(base)/gamelog?league=\(league.slug)&season=\(season)&team=\(team)")!)
        let player = SoccerPlayer(id: id, bio: bio, gamelog: gamelog?["filters"].array.contains { $0["name"].text == "league" } == true ? gamelog : nil, season: season)
        cache.save(player, key)
        return player
    }

    /// Clubs of the league and football players whose name holds the words: the clubs come from the
    /// league's list, the players from ESPN's site search, which knows every league's.
    public func search(_ query: String, clubs: [TeamRef]) async -> [SearchResult] {
        let words = SoccerLibrary.plain(query)
        guard words.count >= 2 else { return [] }
        let teams = clubs.filter { SoccerLibrary.plain($0.name).contains(words) || $0.abbr.lowercased() == words }
            .map { SearchResult(kind: .team, target: $0.id, name: $0.name, image: $0.logo) }
        guard let url = LeagueSearch.url(query), let json = await web.optionalJSON(url, timeout: 8) else { return teams }
        return Array((teams + SoccerLibrary.players(json)).prefix(12))
    }

    /// A name without its accents nor its capitals: "Atlético" is found by "atletico".
    static func plain(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).trimmingCharacters(in: .whitespaces)
    }

    static func players(_ json: JSON) -> [SearchResult] {
        var players: [SearchResult] = []
        for group in json["results"].array where group["type"].text == "player" {
            for content in group["contents"].array where content["sport"].text == "soccer" {
                guard let range = content["uid"].text.range(of: "~a:") else { continue }
                let target = String(content["uid"].text[range.upperBound...].prefix(while: \.isNumber))
                guard !target.isEmpty else { continue }
                players.append(SearchResult(kind: .player, target: target, name: content["displayName"].text,
                                            subtitle: content["subtitle"].text, image: URL(string: content["image"]["default"].text)))
            }
        }
        return players
    }
}
