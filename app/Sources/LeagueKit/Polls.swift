import Foundation
import NBAKit

/// A team's line in a poll.
public struct PollRank: Identifiable, Hashable, Codable, Sendable {
    public var team = TeamRef()
    public var rank = 0
    /// Its rank the week before; 0 when it was not ranked.
    public var previous = 0
    /// "11-2"
    public var record = ""
    public var points = 0
    public var firstPlaceVotes = 0

    public init() {}

    public var id: String { team.id }

    /// The places won since the week before, negative when lost; nil for a team that comes in.
    public var moved: Int? { previous > 0 ? previous - rank : nil }

    init(_ json: JSON) {
        let t = json["team"]
        // A poll names a school by its place ("Georgia") and its team by its nickname ("Bulldogs").
        let school = t["location"].string ?? t["nickname"].text
        team = TeamRef(id: t["id"].text, abbr: t["abbreviation"].text,
                       name: [school, t["name"].text].filter { !$0.isEmpty }.joined(separator: " "),
                       shortName: school, logo: URL(string: t["logos"][0]["href"].string ?? t["logo"].text),
                       color: t["color"].string)
        rank = json["current"].int ?? 0
        previous = json["previous"].int ?? 0
        record = json["recordSummary"].text
        points = Int(json["points"].double ?? 0)
        firstPlaceVotes = json["firstPlaceVotes"].int ?? 0
    }
}

/// A ranking of the college teams: the writers' (AP), the coaches', the playoff committee's.
public struct Poll: Identifiable, Hashable, Codable, Sendable {
    /// ESPN's kind of poll: "ap", "usa" for the coaches, "cfp" for the committee, "tournament" for the
    /// seeds of football's playoff.
    public var kind = ""
    /// "AP Top 25"
    public var name = ""
    /// "AP Poll"
    public var short = ""
    /// "Week 15"
    public var week = ""
    public var ranks: [PollRank] = []
    /// The teams that got votes without being among the 25.
    public var others: [PollRank] = []

    public init() {}

    public var id: String { kind }

    /// The seeds of the playoff are not a poll to read: they are the tree's.
    public var seeding: Bool { kind == "tournament" }

    /// What the menu of the polls calls it.
    public var title: String {
        switch kind {
        case "ap": "AP Top 25"
        case "usa": "Coaches"
        case "cfp": "CFP"
        default: short.isEmpty ? name : short
        }
    }

    public static func parse(_ json: JSON) -> [Poll] {
        json["rankings"].array.compactMap { item in
            var poll = Poll()
            poll.kind = item["type"].text
            poll.name = item["name"].text
            poll.short = item["shortName"].text
            poll.week = item["occurrence"]["displayValue"].string ?? item["shortHeadline"].text
            poll.ranks = item["ranks"].array.map { PollRank($0) }.filter { $0.rank > 0 }.sorted { $0.rank < $1.rank }
            poll.others = item["others"].array.map { PollRank($0) }.sorted { $0.points > $1.points }
            return poll.ranks.isEmpty ? nil : poll
        }
    }
}

/// A team's line in the standings of its conference.
public struct ConferenceLine: Identifiable, Hashable, Codable, Sendable {
    public var team = TeamRef()
    /// "11-2", every game counted.
    public var overall = ""
    /// "7-1", against the teams of the conference: what the conference ranks its teams by.
    public var conference = ""
    public var home = ""
    public var away = ""
    /// "W4"
    public var streak = ""
    public var pointsFor = 0
    public var pointsAgainst = 0
    /// Against the teams the AP ranks.
    public var ranked = ""
    /// The team's place in the conference, as ESPN orders it.
    public var seed = 0

    public init() {}

    public var id: String { team.id }
    public var diff: Int { pointsFor - pointsAgainst }

    init(_ entry: JSON) {
        let t = entry["team"]
        team = TeamRef(id: t["id"].text, abbr: t["abbreviation"].text, name: t["displayName"].text,
                       shortName: t["shortDisplayName"].string, logo: URL(string: t["logos"][0]["href"].text))
        // Several figures share a name ("streak" at home, away…): the kind tells them apart.
        var stats: [String: JSON] = [:]
        for stat in entry["stats"].array { stats[stat["type"].text] = stat }
        func text(_ kind: String) -> String { stats[kind]?["displayValue"].text ?? "" }
        overall = text("total")
        conference = text("vsconf")
        home = stats["homerecord"] != nil ? text("homerecord") : text("home")
        away = stats["awayrecord"] != nil ? text("awayrecord") : text("road")
        streak = text("streak")
        pointsFor = Int(stats["pointsfor"]?["value"].double ?? 0)
        pointsAgainst = Int(stats["pointsagainst"]?["value"].double ?? 0)
        ranked = text("vsaprankedteams")
        seed = Int(stats["playoffseed"]?["value"].double ?? 0)
    }

    /// The games won and lost of a record: "7-1" -> (7, 1).
    static func split(_ record: String) -> (won: Int, lost: Int) {
        let parts = record.split(separator: "-").map { Int($0) ?? 0 }
        return (parts.first ?? 0, parts.count > 1 ? parts[1] : 0)
    }

    /// The share of the games won, of a record; -1 when none was played.
    static func share(_ record: String) -> Double {
        let (won, lost) = split(record)
        return won + lost == 0 ? -1 : Double(won) / Double(won + lost)
    }
}

/// A conference and its teams, the best record in the conference first.
public struct ConferenceTable: Identifiable, Hashable, Codable, Sendable {
    /// ESPN's number of the conference, which its scores can be asked by.
    public var id = ""
    /// "Southeastern Conference"
    public var name = ""
    /// "SEC"
    public var short = ""
    public var teams: [ConferenceLine] = []

    public init() {}

    /// The conferences of a college league, in ESPN's order (by name), from its standings.
    public static func parse(_ json: JSON) -> [ConferenceTable] {
        json["children"].array.compactMap { child in
            var table = ConferenceTable()
            table.id = child["id"].text
            table.name = child["name"].text
            table.short = child["shortName"].string ?? child["abbreviation"].text
            // ESPN's seed is the conference's own order once its games are played; before that, and
            // among teams it leaves level, the records order them.
            table.teams = child["standings"]["entries"].array.map { ConferenceLine($0) }.sorted { a, b in
                let (ca, cb) = (ConferenceLine.share(a.conference), ConferenceLine.share(b.conference))
                if ca != cb { return ca > cb }
                let (oa, ob) = (ConferenceLine.share(a.overall), ConferenceLine.share(b.overall))
                if oa != ob { return oa > ob }
                return a.team.name < b.team.name
            }
            return table.teams.isEmpty ? nil : table
        }
    }
}

public extension [ConferenceTable] {
    /// The conference of each team, by ESPN's id of the team.
    var byTeam: [String: ConferenceTable.ID] {
        var map: [String: String] = [:]
        for table in self {
            for line in table.teams { map[line.team.id] = table.id }
        }
        return map
    }
}

public extension LeagueLibrary {
    /// The polls of a college league, kept for an hour: they change once a week.
    func polls(force: Bool = false) async -> [Poll]? {
        let key = key("polls")
        let cached = cache.load([Poll].self, key)
        if !force, let cached, cached.age < 3600 { return cached.value }
        if let json = await web.optionalJSON(URL(string: "\(league.site)/rankings")!, timeout: 10) {
            let polls = Poll.parse(json)
            if !polls.isEmpty {
                cache.save(polls, key)
                return polls
            }
        }
        return cached?.value
    }

    /// The standings of a college league conference by conference, kept for 5 minutes.
    func conferences(force: Bool = false) async -> [ConferenceTable]? {
        let key = key("conferences")
        let cached = cache.load([ConferenceTable].self, key)
        if !force, let cached, cached.age < 300 { return cached.value }
        let group = league.group.map { "?group=\($0)" } ?? ""
        if let json = await web.optionalJSON(URL(string: "\(league.standings)\(group)")!, timeout: 15) {
            let tables = ConferenceTable.parse(json)
            if !tables.isEmpty {
                cache.save(tables, key)
                return tables
            }
        }
        return cached?.value
    }
}
