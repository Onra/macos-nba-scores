import Foundation
import NBAKit

/// A team's line in the standings.
public struct MLBStanding: Identifiable, Hashable, Codable, Sendable {
    public var team = TeamRef()
    public var wins = 0
    public var losses = 0
    /// ".578"
    public var pct = ""
    /// Games behind the leader of its division: "4.5", "-" for the leader.
    public var gamesBehind = ""
    public var home = ""
    public var road = ""
    public var lastTen = ""
    /// "W3"
    public var streak = ""
    public var runsFor = 0
    public var runsAgainst = 0
    /// The team's rank in its league, as the playoffs would seed it: the three division winners first,
    /// then the wild cards.
    public var seed = 0
    /// What the team has secured, in ESPN's letters for baseball: "*" the best record of its league,
    /// "x" its division, "y" a wild card, "z" a place in the playoffs, "e" nothing left to play for.
    public var clincher = ""

    public init() {}

    public var id: String { team.id }
    public var record: String { "\(wins)-\(losses)" }
    public var diff: Int { runsFor - runsAgainst }
    /// The share of its games it won, to sort by.
    public var share: Double { wins + losses > 0 ? Double(wins) / Double(wins + losses) : 0 }

    init(_ entry: JSON) {
        let t = entry["team"]
        team = TeamRef(id: t["id"].text, abbr: t["abbreviation"].text, name: t["displayName"].text,
                       shortName: t["shortDisplayName"].string, logo: URL(string: t["logos"][0]["href"].text))
        var stats: [String: JSON] = [:]
        for stat in entry["stats"].array { stats[stat["name"].text] = stat }
        func int(_ name: String) -> Int { Int(stats[name]?["value"].double ?? Double(stats[name]?["displayValue"].text ?? "") ?? 0) }
        func text(_ name: String) -> String { stats[name]?["displayValue"].text ?? "" }
        wins = int("wins")
        losses = int("losses")
        pct = text("winPercent")
        gamesBehind = text("divisionGamesBehind").isEmpty ? text("gamesBehind") : text("divisionGamesBehind")
        home = text("Home")
        road = text("Road")
        lastTen = text("Last Ten Games")
        streak = text("streak")
        runsFor = int("pointsFor")
        runsAgainst = int("pointsAgainst")
        seed = int("playoffSeed")
        clincher = text("clincher")
    }
}

public struct MLBDivision: Identifiable, Hashable, Codable, Sendable {
    /// "AL East"
    public var name = ""
    public var teams: [MLBStanding] = []
    public var id: String { name }
}

/// A team in the race for the wild cards: how far it is from the last of them.
public struct WildCardLine: Identifiable, Hashable, Sendable {
    public var standing = MLBStanding()
    /// "+2.5" for a team that holds a wild card, "1.5" for one that chases, "-" for the last one in.
    public var behind = ""
    public var id: String { standing.id }
}

public struct MLBLeague: Identifiable, Hashable, Codable, Sendable {
    /// "AL"
    public var name = ""
    public var divisions: [MLBDivision] = []
    public var id: String { name }

    /// How many teams of a league go to the playoffs: three division winners and three wild cards.
    public static let playoffSpots = 6
    public static let wildCards = 3

    /// The three division leaders, the best record first.
    public var leaders: [MLBStanding] {
        divisions.compactMap(\.teams.first).sorted { ($0.share, $1.team.name) > ($1.share, $0.team.name) }
    }

    /// The other teams by record, each with its distance to the third wild card.
    public var wildCard: [WildCardLine] {
        let rest = divisions.flatMap { $0.teams.dropFirst() }.sorted { ($0.share, $1.team.name) > ($1.share, $0.team.name) }
        guard rest.count >= MLBLeague.wildCards else { return rest.map { WildCardLine(standing: $0) } }
        let last = rest[MLBLeague.wildCards - 1]
        return rest.enumerated().map { index, team in
            let games = Double((last.wins - team.wins) + (team.losses - last.losses)) / 2
            let text = games == 0 ? "-" : (games < 0 ? "+" : "") + MLBLeague.trim(abs(games))
            return WildCardLine(standing: team, behind: index == MLBLeague.wildCards - 1 ? "-" : text)
        }
    }

    static func trim(_ value: Double) -> String {
        value == value.rounded() ? String(Int(value)) : String(value)
    }
}

/// The standings of a season: two leagues of three divisions of five teams.
public struct MLBStandings: Hashable, Codable, Sendable {
    /// The season, by the year it is played in.
    public var season = 0
    public var leagues: [MLBLeague] = []

    /// The first season of today's six divisions, and of ESPN's standings by division.
    public static let firstSeason = 2002

    public init() {}

    public init(_ json: JSON) {
        season = json["season"]["year"].int ?? json["seasons"][0]["year"].int ?? 0
        leagues = json["children"].array.map { league in
            MLBLeague(name: MLBStandings.short(league["abbreviation"].string ?? league["name"].text), divisions: league["children"].array.map { division in
                MLBDivision(name: MLBStandings.short(division["name"].text),
                            teams: division["standings"]["entries"].array.map { MLBStanding($0) }
                                .sorted { ($0.share, $1.team.name) > ($1.share, $0.team.name) })
            })
        }
    }

    /// "American League East" -> "AL East"
    static func short(_ name: String) -> String {
        name.replacingOccurrences(of: "American League", with: "AL").replacingOccurrences(of: "National League", with: "NL")
    }

    public var isEmpty: Bool { leagues.allSatisfy { $0.divisions.allSatisfy(\.teams.isEmpty) } }

    /// A team's line and its rank in its division, from 1.
    public func place(team id: String) -> (line: MLBStanding, division: String, rank: Int)? {
        for league in leagues {
            for division in league.divisions {
                if let index = division.teams.firstIndex(where: { $0.team.id == id }) {
                    return (division.teams[index], division.name, index + 1)
                }
            }
        }
        return nil
    }
}
