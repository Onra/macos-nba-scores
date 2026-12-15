import Foundation
import NBAKit

/// A team's line in the standings. Hockey counts points: two a win, one a loss after the third period.
public struct NHLStanding: Identifiable, Hashable, Codable, Sendable {
    public var team = TeamRef()
    public var games = 0
    public var wins = 0
    public var losses = 0
    /// The losses in overtime or in a shootout, worth a point.
    public var overtimeLosses = 0
    public var points = 0
    /// The wins in regulation, which break a tie in points.
    public var regulationWins = 0
    public var goalsFor = 0
    public var goalsAgainst = 0
    public var home = ""
    public var road = ""
    /// "6-2-2"
    public var lastTen = ""
    public var streak = ""
    /// ESPN's rank of the team in its conference.
    public var seed = 0
    /// What the team has secured: "*" the best record of the league, "z" of its conference, "y" its
    /// division, "x" a place in the playoffs, "e" nothing left to play for.
    public var clincher = ""

    public init() {}

    public var id: String { team.id }
    /// "22-9-5"
    public var record: String { "\(wins)-\(losses)-\(overtimeLosses)" }
    public var diff: Int { goalsFor - goalsAgainst }

    init(_ entry: JSON) {
        let t = entry["team"]
        team = TeamRef(id: t["id"].text, abbr: t["abbreviation"].text, name: t["displayName"].text,
                       shortName: t["shortDisplayName"].string, logo: URL(string: t["logos"][0]["href"].text))
        var stats: [String: JSON] = [:]
        for stat in entry["stats"].array { stats[stat["name"].text] = stat }
        func int(_ name: String) -> Int { Int(stats[name]?["value"].double ?? Double(stats[name]?["displayValue"].text ?? "") ?? 0) }
        func text(_ name: String) -> String { stats[name]?["displayValue"].text ?? "" }
        games = int("gamesPlayed")
        wins = int("wins")
        losses = int("losses")
        overtimeLosses = int("otLosses")
        points = int("points")
        regulationWins = int("regWins")
        goalsFor = int("pointsFor")
        goalsAgainst = int("pointsAgainst")
        home = text("Home")
        road = text("Road")
        // "6-2-2, 0 PTS"
        lastTen = text("Last Ten Games").split(separator: ",").first.map(String.init) ?? ""
        streak = text("streak")
        seed = int("playoffSeed")
        clincher = text("clincher")
    }

    /// The order of the standings: points, then regulation wins, then ESPN's own rank.
    static func ahead(_ a: NHLStanding, _ b: NHLStanding) -> Bool {
        (a.points, a.regulationWins, -a.seed) > (b.points, b.regulationWins, -b.seed)
    }
}

public struct NHLDivision: Identifiable, Hashable, Codable, Sendable {
    /// "Atlantic"
    public var name = ""
    public var teams: [NHLStanding] = []
    public var id: String { name }

    /// The three teams the division sends to the playoffs.
    public var top: [NHLStanding] { Array(teams.prefix(NHLConference.perDivision)) }
}

public struct NHLConference: Identifiable, Hashable, Codable, Sendable {
    /// "Eastern"
    public var name = ""
    public var divisions: [NHLDivision] = []
    public var id: String { name }

    public static let perDivision = 3
    public static let wildCards = 2

    /// The teams outside the first three of their division, by points: the first two take the wild cards.
    public var wildCard: [NHLStanding] {
        divisions.flatMap { $0.teams.dropFirst(NHLConference.perDivision) }.sorted(by: NHLStanding.ahead)
    }

    /// The divisions, the one whose winner has the better record first: that winner meets the second
    /// wild card, the other the first.
    public var seeded: [NHLDivision] {
        divisions.sorted { a, b in
            guard let x = a.teams.first, let y = b.teams.first else { return !a.teams.isEmpty }
            return NHLStanding.ahead(x, y)
        }
    }
}

/// The standings of a season: two conferences of two divisions of eight teams.
public struct NHLStandings: Hashable, Codable, Sendable {
    /// The season, by the year it ends.
    public var season = 0
    public var conferences: [NHLConference] = []

    /// The first season of today's four divisions and of the wild cards.
    public static let firstSeason = 2014

    public init() {}

    public init(_ json: JSON) {
        season = json["season"]["year"].int ?? json["seasons"][0]["year"].int ?? 0
        conferences = json["children"].array.map { conference in
            NHLConference(name: conference["name"].text.replacingOccurrences(of: " Conference", with: ""), divisions: conference["children"].array.map { division in
                NHLDivision(name: division["name"].text.replacingOccurrences(of: " Division", with: ""),
                            teams: division["standings"]["entries"].array.map { NHLStanding($0) }.sorted(by: NHLStanding.ahead))
            })
        }
    }

    public var isEmpty: Bool { conferences.allSatisfy { $0.divisions.allSatisfy(\.teams.isEmpty) } }

    /// A team's line and its rank in its division, from 1.
    public func place(team id: String) -> (line: NHLStanding, division: String, rank: Int)? {
        for conference in conferences {
            for division in conference.divisions {
                if let index = division.teams.firstIndex(where: { $0.team.id == id }) {
                    return (division.teams[index], division.name, index + 1)
                }
            }
        }
        return nil
    }
}
