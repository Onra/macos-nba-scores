import Foundation
import LeagueKit
import NBAKit

/// A team's line in the WNBA's standings.
public struct WNBAStanding: Identifiable, Hashable, Codable, Sendable {
    public var team = TeamRef()
    /// "Eastern"
    public var conference = ""
    public var wins = 0
    public var losses = 0
    /// ".682"
    public var pct = ""
    /// Behind the first of its conference: "-", "2.5".
    public var gamesBehind = ""
    public var home = ""
    public var road = ""
    /// Against the teams of its conference.
    public var inConference = ""
    public var lastTen = ""
    public var streak = ""
    /// The points it scores and gives up a game, and the gap between them: "91.3", "84.5", "+6.8".
    public var pointsFor = ""
    public var pointsAgainst = ""
    public var diff = ""
    /// ESPN's rank of the team in its conference.
    public var conferenceRank = 0
    /// Its rank in the league, from 1: the first eight play the playoffs, whatever their conference.
    public var seed = 0
    /// What the team has secured: "*" the best record of the league, "x" a place in the playoffs,
    /// "e" nothing left to play for.
    public var clincher = ""

    public init() {}

    public var id: String { team.id }
    public var record: String { "\(wins)-\(losses)" }
    var ratio: Double { wins + losses > 0 ? Double(wins) / Double(wins + losses) : 0 }

    init(_ entry: JSON, conference: String) {
        let t = entry["team"]
        team = TeamRef(id: t["id"].text, abbr: t["abbreviation"].text, name: t["displayName"].text,
                       shortName: t["shortDisplayName"].string, logo: URL(string: t["logos"][0]["href"].text))
        self.conference = conference
        var stats: [String: JSON] = [:]
        for stat in entry["stats"].array { stats[stat["type"].text] = stat }
        func int(_ type: String) -> Int { Int(stats[type]?["value"].double ?? Double(stats[type]?["displayValue"].text ?? "") ?? 0) }
        func text(_ type: String) -> String { stats[type]?["displayValue"].text ?? "" }
        wins = int("wins")
        losses = int("losses")
        pct = text("winpercent")
        gamesBehind = text("gamesbehind")
        home = text("home")
        road = text("road")
        inConference = text("vsconf")
        lastTen = text("lasttengames")
        streak = text("streak")
        pointsFor = text("avgpointsfor")
        pointsAgainst = text("avgpointsagainst")
        diff = text("differential")
        conferenceRank = int("playoffseed")
        // "cx": only the letter the app explains.
        clincher = ["*", "x", "e"].first { text("clincher").contains($0) } ?? ""
    }
}

public struct WNBAConference: Identifiable, Hashable, Codable, Sendable {
    /// "Eastern"
    public var name = ""
    public var teams: [WNBAStanding] = []
    public var id: String { name }
}

/// The standings of a WNBA season: two conferences, and the league as one table, which is what counts.
public struct WNBAStandings: Hashable, Codable, Sendable {
    /// The teams the playoffs take, the best records of the league.
    public static let playoffTeams = 8

    /// The season, by its year.
    public var season = 0
    public var conferences: [WNBAConference] = []
    /// Every team, the best record first.
    public var league: [WNBAStanding] = []

    public init() {}

    public init(_ json: JSON) {
        season = json["season"]["year"].int ?? json["seasons"][0]["year"].int ?? 0
        var all: [WNBAStanding] = []
        for child in json["children"].array {
            let name = child["name"].text.replacingOccurrences(of: " Conference", with: "")
            all += child["standings"]["entries"].array.map { WNBAStanding($0, conference: name) }
        }
        // Level on wins and losses: ESPN's order inside a conference, then the gap in points, for want
        // of the games between the two.
        all.sort { a, b in
            if a.ratio != b.ratio { return a.ratio > b.ratio }
            if a.conference == b.conference { return a.conferenceRank < b.conferenceRank }
            return (Double(a.diff) ?? 0) > (Double(b.diff) ?? 0)
        }
        for index in all.indices { all[index].seed = index + 1 }
        league = all
        conferences = json["children"].array.map { child in
            let name = child["name"].text.replacingOccurrences(of: " Conference", with: "")
            return WNBAConference(name: name, teams: all.filter { $0.conference == name })
        }
    }

    public var isEmpty: Bool { league.isEmpty }
}

/// The WNBA's playoffs as a tree. The eight best records of the league, seeded 1 to 8 whatever their
/// conference: the 1 plays the 8, the 4 the 5, the 2 the 7, the 3 the 6, and the tree is not redrawn
/// after a round. The first round is the best of three, the semifinals of five, the finals of seven.
public enum WNBABracket {
    /// The wins that take a series of each round.
    static let need = [2, 3, 4]
    /// The first round, by seed, in the order of the tree.
    static let pairs = [(1, 8), (4, 5), (2, 7), (3, 6)]

    /// The teams whose playoff games are to be had.
    public static func teams(_ standings: WNBAStandings) -> [String] {
        standings.league.prefix(WNBAStandings.playoffTeams).map(\.team.id)
    }

    /// `games`: the playoff games of each of those teams, seen from it, in order, by ESPN's id of the
    /// team. With none played or scheduled, the tree is what the standings give today.
    public static func tree(standings: WNBAStandings, games: [String: [ClubGame]]) -> PlayoffTree {
        let started = games.values.contains { !$0.isEmpty }
        let known = Dictionary(standings.league.map { ($0.team.id, $0) }, uniquingKeysWith: { a, _ in a })
        func team(_ id: String) -> PlayoffTeam? {
            known[id].map { PlayoffTeam(id: $0.team.id, abbr: $0.team.abbr, logo: $0.team.logo, seed: $0.seed) }
        }
        func series(_ a: PlayoffTeam?, _ b: PlayoffTeam?, round: Int, id: String) -> PlayoffSlot {
            PlayoffSlot.series(a, b, games: a.flatMap { games[$0.id] } ?? [], need: need[round], id: id, started: started)
        }
        func through(_ slot: PlayoffSlot) -> PlayoffTeam? { slot.winner.flatMap { team($0.id) } }
        guard standings.league.count >= WNBAStandings.playoffTeams else { return PlayoffTree() }

        let first = pairs.map { pair -> PlayoffSlot in
            let top = standings.league[pair.0 - 1].team.id
            // The team it played first, whatever the standings say of two teams level.
            let other = games[top]?.first?.opp.id ?? standings.league[pair.1 - 1].team.id
            return series(team(top), team(other), round: 0, id: "first-\(pair.0)")
        }
        let semis = [series(through(first[0]), through(first[1]), round: 1, id: "semi-1"),
                     series(through(first[2]), through(first[3]), round: 1, id: "semi-2")]
        let final = series(through(semis[0]), through(semis[1]), round: 2, id: "finals")
        return PlayoffTree(rounds: [PlayoffRound(title: "First Round", slots: first), PlayoffRound(title: "Semifinals", slots: semis),
                                    PlayoffRound(title: "Finals", slots: [final])],
                           champion: through(final), projected: !started)
    }
}

public extension HoopsLibrary {
    /// The WNBA's standings of a season (its year; 0 for the one ESPN takes for the current one), kept
    /// for 5 minutes; what was kept is the answer when ESPN can't be reached.
    func standings(season: Int = 0, force: Bool = false) async -> WNBAStandings? {
        let key = shared.key("standings-\(season)")
        let cached = shared.cache.load(WNBAStandings.self, key)
        if !force, let cached, cached.age < 300 { return cached.value }
        if let json = await shared.web.optionalJSON(URL(string: league.standings + (season > 0 ? "?season=\(season)" : ""))!) {
            let standings = WNBAStandings(json)
            if !standings.isEmpty {
                shared.cache.save(standings, key)
                return standings
            }
        }
        return cached?.value
    }
}
