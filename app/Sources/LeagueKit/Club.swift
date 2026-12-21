import Foundation
import NBAKit

/// A game of a team's season, seen from that team.
public struct ClubGame: Identifiable, Hashable, Codable, Sendable {
    public var id = ""
    public var week = 0
    /// "Week 14", "Wild Card"
    public var weekText = ""
    public var seasonType = 2
    public var date: Date?
    public var timeValid = true
    public var atHome = false
    public var opp = TeamRef()
    /// "pre", "in", "post"
    public var state = "pre"
    public var us = ""
    public var them = ""
    public var won: Bool?
    public var network = ""

    /// "W", "L", "T" once the game is over.
    public var result: String {
        guard state == "post" else { return "" }
        return won == true ? "W" : us == them ? "T" : "L"
    }
}

/// A player of a team's roster.
public struct ClubPlayer: Identifiable, Hashable, Codable, Sendable {
    public var id = ""
    public var name = ""
    public var jersey = ""
    public var pos = ""
    public var age: Int?
    public var height = ""
    public var weight = ""
    /// Seasons in the league; 0 for a rookie.
    public var experience: Int?
    public var college = ""
    public var headshot: URL?
    /// "Questionable", "Injured Reserve"; empty for a fit player.
    public var injury = ""
}

/// A part of a roster: the offence, the defence, the special teams, and those who can't play.
public struct ClubUnit: Identifiable, Hashable, Codable, Sendable {
    public var title = ""
    public var players: [ClubPlayer] = []
    public var id: String { title }
}

/// A team's page: who it is, its season game by game, and its players.
public struct ClubPage: Hashable, Codable, Sendable {
    public var team = TeamRef()
    /// "10-3"
    public var record = ""
    /// "2nd in NFC North"
    public var standing = ""
    public var venue = ""
    public var city = ""
    public var coach = ""
    /// The season, by the year it starts.
    public var season = 0
    /// The week the team rests.
    public var bye: Int?
    public var games: [ClubGame] = []
    public var roster: [ClubUnit] = []

    public init() {}

    /// What to call the parts of a roster that ESPN names in one word; the others keep ESPN's name.
    static let parts = [
        "offense": "Offense", "defense": "Defense", "specialTeam": "Special teams",
        "injuredReserveOrOut": "Injured reserve", "suspended": "Suspended", "practiceSquad": "Practice squad",
    ]

    /// `schedules`: the regular season, then the playoffs when there are some.
    public init(id: String, info: JSON, roster rosterJSON: JSON?, schedules: [JSON]) {
        let t = info["team"]
        team = TeamRef(id: t["id"].string ?? id, abbr: t["abbreviation"].text, name: t["displayName"].text,
                       shortName: t["shortDisplayName"].string, logo: URL(string: t["logos"][0]["href"].text),
                       color: t["color"].string, alternateColor: t["alternateColor"].string)
        record = t["record"]["items"].array.first { $0["type"].text == "total" }?["summary"].text ?? ""
        standing = t["standingSummary"].text
        venue = t["franchise"]["venue"]["fullName"].text
        let address = t["franchise"]["venue"]["address"]
        city = [address["city"].text, address["state"].text].filter { !$0.isEmpty }.joined(separator: ", ")
        if let head = rosterJSON?["coach"][0] {
            coach = [head["firstName"].text, head["lastName"].text].filter { !$0.isEmpty }.joined(separator: " ")
        }
        season = schedules.first?["season"]["year"].int ?? 0
        bye = schedules.first?["byeWeek"].int
        games = schedules.flatMap { $0["events"].array }.map { ClubPage.game($0, team: team.id) }
            .sorted { ($0.date ?? .distantFuture) < ($1.date ?? .distantFuture) }
        // The parts of the roster in ESPN's order: the units of a football team, the positions of a baseball one.
        // A basketball team's is one list of players, with no parts.
        let listed = rosterJSON?["athletes"].array ?? []
        let groups = listed.first?["items"].exists == false && !listed.isEmpty ? [JSON(["position": "players", "items": listed.compactMap(\.raw)] as [String: Any])] : listed
        roster = groups.compactMap { group in
            let key = group["position"].text
            let title = ClubPage.parts[key] ?? key.prefix(1).uppercased() + key.dropFirst()
            let players = group["items"].array.map { a in
                ClubPlayer(id: a["id"].text, name: a["displayName"].text, jersey: a["jersey"].text,
                                pos: a["position"]["abbreviation"].text, age: a["age"].int,
                                height: a["displayHeight"].text, weight: a["displayWeight"].text,
                                experience: a["experience"]["years"].int, college: a["college"]["name"].text,
                                headshot: URL(string: a["headshot"]["href"].text),
                                injury: a["injuries"][0]["status"].text)
            }
            return players.isEmpty ? nil : ClubUnit(title: title, players: players)
        }
    }

    /// The games of one of ESPN's schedules of a team, seen from that team, in the order they are played.
    public static func games(_ schedule: JSON, team id: String) -> [ClubGame] {
        schedule["events"].array.map { game($0, team: id) }.sorted { ($0.date ?? .distantFuture) < ($1.date ?? .distantFuture) }
    }

    static func game(_ e: JSON, team id: String) -> ClubGame {
        let comp = e["competitions"][0]
        var game = ClubGame(id: e["id"].text, week: e["week"]["number"].int ?? 0, weekText: e["week"]["text"].text,
                               seasonType: e["seasonType"]["type"].int ?? 2, date: Game.tipoff(e["date"].text),
                               timeValid: e["timeValid"].bool != false)
        game.state = comp["status"]["type"]["state"].string ?? "pre"
        game.network = comp["broadcasts"][0]["media"]["shortName"].text
        for c in comp["competitors"].array {
            // The schedule writes a score as an object, the scoreboard as a string.
            let score = c["score"]["displayValue"].string ?? c["score"].text
            if c["team"]["id"].text == id {
                game.atHome = c["homeAway"].text == "home"
                game.us = score
                game.won = c["winner"].bool
            } else {
                let t = c["team"]
                game.opp = TeamRef(id: t["id"].text, abbr: t["abbreviation"].text, name: t["displayName"].text,
                                   shortName: t["shortDisplayName"].string, logo: URL(string: t["logos"][0]["href"].text))
                game.them = score
            }
        }
        return game
    }

    /// The next game to be played, or the one being played.
    public var next: ClubGame? { games.first { $0.state != "post" } }
}
