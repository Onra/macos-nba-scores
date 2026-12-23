import Foundation
import NBAKit

/// A player of a club's squad.
public struct SquadPlayer: Identifiable, Hashable, Codable, Sendable {
    public var id = ""
    public var name = ""
    public var jersey = ""
    public var age: Int?
    /// "France"
    public var country = ""
    public var flag: URL?
}

/// The players of a club who hold the same part: its goalkeepers, its defenders.
public struct SquadLine: Identifiable, Hashable, Codable, Sendable {
    public var title = ""
    public var players: [SquadPlayer] = []
    public var id: String { title }
}

/// A club: who it is and its players. Its matches are those of the season, which the scores keep.
public struct Squad: Hashable, Codable, Sendable {
    public var team = TeamRef()
    public var coach = ""
    public var lines: [SquadLine] = []

    static let titles = ["Goalkeeper": "Goalkeepers", "Defender": "Defenders", "Midfielder": "Midfielders", "Forward": "Forwards"]

    public init(id: String, info: JSON, roster: JSON?) {
        let t = info["team"]
        team = TeamRef(id: t["id"].string ?? id, abbr: t["abbreviation"].text, name: t["displayName"].text,
                       shortName: t["shortDisplayName"].string, logo: URL(string: t["logos"][0]["href"].text),
                       color: t["color"].string, alternateColor: t["alternateColor"].string)
        if let head = roster?["coach"][0] {
            coach = [head["firstName"].text, head["lastName"].text].filter { !$0.isEmpty }.joined(separator: " ")
        }
        var order: [String] = []
        var groups: [String: [SquadPlayer]] = [:]
        for a in roster?["athletes"].array ?? [] {
            let position = a["position"]["name"].text
            let title = Squad.titles[position] ?? (position.isEmpty ? "Players" : position)
            if groups[title] == nil { order.append(title) }
            groups[title, default: []].append(SquadPlayer(id: a["id"].text, name: a["displayName"].text, jersey: a["jersey"].text, age: a["age"].int,
                                                          country: a["citizenship"].text, flag: URL(string: a["flag"]["href"].text)))
        }
        let usual = ["Goalkeepers", "Defenders", "Midfielders", "Forwards"]
        lines = (usual.filter { groups[$0] != nil } + order.filter { !usual.contains($0) }).map { title in
            SquadLine(title: title, players: (groups[title] ?? []).sorted { (Int($0.jersey) ?? 999, $0.name) < (Int($1.jersey) ?? 999, $1.name) })
        }
    }
}

/// A match of a player's Champions League season.
public struct PlayerMatch: Identifiable, Hashable, Codable, Sendable {
    public var id = ""
    public var date: Date?
    public var atHome = false
    public var opp = ""
    public var oppLogo: URL?
    /// "W", "D", "L"
    public var result = ""
    /// "4-0"
    public var score = ""
    public var values: [String] = []
}

/// A player's card: who he is, and his Champions League season match by match.
public struct SoccerPlayer: Hashable, Codable, Sendable {
    public var id = ""
    public var name = ""
    public var jersey = ""
    public var position = ""
    public var team = TeamRef()
    public var headshot: URL?
    public var age: Int?
    public var height = ""
    public var weight = ""
    public var country = ""
    public var flag: URL?
    public var birthplace = ""
    /// The season of the matches, by the year it starts.
    public var season = 0
    /// The names of the figures of a match: "G", "A", "SHOT".
    public var labels: [String] = []
    /// The latest first.
    public var matches: [PlayerMatch] = []
    public var totals: [String] = []

    public init(id: String, bio: JSON, gamelog: JSON?, season: Int) {
        let a = bio["athlete"]
        self.id = id
        self.season = season
        name = a["displayName"].text
        jersey = a["jersey"].text
        position = a["position"]["displayName"].text
        let t = a["team"]
        team = TeamRef(id: t["id"].text, abbr: t["abbreviation"].text, name: t["displayName"].text,
                       shortName: t["shortDisplayName"].string, logo: URL(string: t["logos"][0]["href"].text),
                       color: t["color"].string, alternateColor: t["alternateColor"].string)
        headshot = URL(string: a["headshot"]["href"].text)
        age = a["age"].int
        // ESPN counts in inches and pounds, which football does not.
        height = SoccerPlayer.metres(a["displayHeight"].text)
        weight = SoccerPlayer.kilos(a["displayWeight"].text)
        country = a["citizenship"].string ?? a["citizenshipCountry"]["name"].text
        flag = URL(string: a["flag"]["href"].text)
        birthplace = [a["birthPlace"]["city"].text, a["birthPlace"]["country"].text].filter { !$0.isEmpty }.joined(separator: ", ")
        guard let gamelog else { return }
        labels = gamelog["labels"].array.map(\.text)
        let about = gamelog["events"]
        // One part of the season after the other: the league phase, then each round.
        for part in gamelog["seasonTypes"].array {
            for category in part["categories"].array where category["type"].text == "event" {
                for line in category["events"].array {
                    let e = about[line["eventId"].text]
                    guard e.exists else { continue }
                    matches.append(PlayerMatch(id: line["eventId"].text, date: SoccerPlayer.date(e["gameDate"].text),
                                               atHome: e["atVs"].text != "@", opp: e["opponent"]["abbreviation"].string ?? e["opponent"]["displayName"].text,
                                               oppLogo: URL(string: e["opponent"]["logo"].text), result: e["gameResult"].text,
                                               score: e["score"].text, values: line["stats"].array.map(\.text)))
                }
            }
        }
        matches.sort { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
        totals = labels.indices.map { index in
            String(matches.reduce(0) { $0 + (index < $1.values.count ? Int($1.values[index]) ?? 0 : 0) })
        }
    }

    /// `5' 10"` in metres: "1.78 m".
    static func metres(_ text: String) -> String {
        guard let match = text.firstMatch(of: /(\d+)'\s*(\d+)/), let feet = Double(match.1), let inches = Double(match.2) else { return "" }
        return String(format: "%.2f m", (feet * 12 + inches) * 0.0254)
    }

    /// "163 lbs" in kilos: "74 kg".
    static func kilos(_ text: String) -> String {
        guard let pounds = text.firstMatch(of: /(\d+)\s*lbs/).flatMap({ Double($0.1) }) else { return "" }
        return "\(Int((pounds * 0.4536).rounded())) kg"
    }

    /// "2026-12-02T18:00:00.000+00:00"
    static func date(_ text: String) -> Date? {
        (try? Date(text, strategy: .iso8601.year().month().day().time(includingFractionalSeconds: true).timeZone(separator: .colon)))
            ?? Game.tipoff(text)
    }
}
