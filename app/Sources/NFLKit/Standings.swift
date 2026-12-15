import Foundation
import NBAKit

/// A team's line in the standings.
public struct NFLStanding: Identifiable, Hashable, Codable, Sendable {
    public var team = TeamRef()
    public var wins = 0
    public var losses = 0
    public var ties = 0
    /// ".692"
    public var pct = ""
    public var pointsFor = 0
    public var pointsAgainst = 0
    /// "W3", "L1"
    public var streak = ""
    public var home = ""
    public var road = ""
    /// Against the teams of its division, which it meets twice.
    public var division = ""
    public var conference = ""
    /// The team's rank in its conference, as the playoffs would seed it today: the four division
    /// winners first, then the wild cards.
    public var seed = 0
    /// What the team has secured: "z" the first seed and its week of rest, "y" its division, "x" a place
    /// in the playoffs, "e" nothing left to play for.
    public var clincher = ""

    public init() {}

    public var id: String { team.id }

    /// "9-4", and "9-3-1" once a game was tied.
    public var record: String { ties > 0 ? "\(wins)-\(losses)-\(ties)" : "\(wins)-\(losses)" }

    public var diff: Int { pointsFor - pointsAgainst }

    init(_ entry: JSON) {
        let t = entry["team"]
        team = TeamRef(id: t["id"].text, abbr: t["abbreviation"].text, name: t["displayName"].text,
                       shortName: t["shortDisplayName"].string, logo: URL(string: t["logos"][0]["href"].text))
        var stats: [String: JSON] = [:]
        for stat in entry["stats"].array { stats[stat["name"].text] = stat }
        func int(_ name: String) -> Int { Int(stats[name]?["value"].double ?? 0) }
        func text(_ name: String) -> String { stats[name]?["displayValue"].text ?? "" }
        wins = int("wins")
        losses = int("losses")
        ties = int("ties")
        pct = text("winPercent")
        pointsFor = int("pointsFor")
        pointsAgainst = int("pointsAgainst")
        streak = text("streak")
        home = text("Home")
        road = text("Road")
        division = text("vs. Div.")
        conference = text("vs. Conf.")
        seed = int("playoffSeed")
        clincher = text("clincher")
    }
}

public struct NFLDivision: Identifiable, Hashable, Codable, Sendable {
    /// "AFC East"
    public var name = ""
    public var teams: [NFLStanding] = []

    public var id: String { name }
    /// "East"
    public var short: String { name.split(separator: " ").last.map(String.init) ?? name }
}

public struct NFLConference: Identifiable, Hashable, Codable, Sendable {
    /// "AFC"
    public var name = ""
    public var divisions: [NFLDivision] = []

    public var id: String { name }

    /// The teams of the conference by seed: the playoffs take the first seven.
    public var seeds: [NFLStanding] {
        divisions.flatMap(\.teams).sorted { ($0.seed, $1.pct) < ($1.seed, $0.pct) }
    }

    /// How many teams of a conference go to the playoffs: four division winners and three wild cards.
    public static let playoffSpots = 7
}

/// The standings of a season: two conferences of four divisions of four teams.
public struct NFLStandings: Hashable, Codable, Sendable {
    /// The season, by the year it starts.
    public var season = 0
    public var conferences: [NFLConference] = []

    /// The first season ESPN's standings answer for with divisions as they are today.
    public static let firstSeason = 2002

    public init() {}

    public init(_ json: JSON) {
        season = json["season"]["year"].int ?? json["seasons"][0]["year"].int ?? 0
        conferences = json["children"].array.map { conference in
            NFLConference(name: conference["abbreviation"].string ?? conference["name"].text, divisions: conference["children"].array.map { division in
                NFLDivision(name: division["name"].text,
                            teams: division["standings"]["entries"].array.map { NFLStanding($0) }
                                .sorted { ($0.seed, $1.wins) < ($1.seed, $0.wins) })
            })
        }
    }

    public var isEmpty: Bool { conferences.allSatisfy { $0.divisions.allSatisfy(\.teams.isEmpty) } }

    /// The division of each team, by ESPN's id of the team: "NFC North".
    public var divisions: [String: String] {
        var map: [String: String] = [:]
        for conference in conferences {
            for division in conference.divisions {
                for line in division.teams { map[line.team.id] = division.name }
            }
        }
        return map
    }

    public func line(team id: String) -> NFLStanding? {
        for conference in conferences {
            for division in conference.divisions {
                if let line = division.teams.first(where: { $0.team.id == id }) { return line }
            }
        }
        return nil
    }
}
