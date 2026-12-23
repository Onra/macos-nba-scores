import Foundation
import NBAKit

/// Something that happened in a match and that its page tells: a goal, a card, a change of players.
public struct MatchEvent: Identifiable, Hashable, Sendable {
    public enum Kind: String, Sendable {
        case goal, penalty, ownGoal, missedPenalty, yellow, secondYellow, red, substitution
    }

    public var id = ""
    public var kind = Kind.goal
    /// "67'", "90'+4'"
    public var minute = ""
    /// For the home team.
    public var home = true
    /// Who scored, was booked, or came on.
    public var player = ""
    public var playerID = ""
    /// Who gave the goal, or who went off.
    public var other = ""

    public var isGoal: Bool { kind == .goal || kind == .penalty || kind == .ownGoal }
}

/// A figure of a match for both teams: "Possession", "43.5", "56.5".
public struct MatchStat: Identifiable, Hashable, Sendable {
    public var label = ""
    public var home = ""
    public var away = ""
    /// The share of the home team in the two figures, 0 to 1.
    public var share = 0.5
    public var id: String { label }
}

/// A player on a team's sheet for a match.
public struct LineupPlayer: Identifiable, Hashable, Sendable {
    public var id = ""
    public var name = ""
    public var jersey = ""
    /// "G", "CD-L", "RB"; empty for a substitute.
    public var pos = ""
    public var starter = false
    /// The minute he went off or came on.
    public var off = ""
    public var on = ""
    public var goals = 0
    public var yellow = false
    public var red = false
    var place = 0
}

public struct Lineup: Hashable, Sendable {
    public var team = TeamRef()
    /// "4-3-3"
    public var formation = ""
    public var starters: [LineupPlayer] = []
    /// Those who came on first, then the others.
    public var bench: [LineupPlayer] = []
}

/// A match in full: ESPN's game summary.
public struct MatchDetail: Sendable {
    public var match = Match()
    public var events: [MatchEvent] = []
    public var stats: [MatchStat] = []
    /// The home team's, then the away team's; empty until the sheets are out.
    public var lineups: [Lineup] = []
    public var attendance: Int?
    public var referee = ""
    /// ESPN's own report of the match.
    public var article: Article?

    /// The figures shown, in this order, as ESPN names them.
    static let shown: [(name: String, label: String)] = [
        ("possessionPct", "Possession"), ("totalShots", "Shots"), ("shotsOnTarget", "Shots on target"),
        ("wonCorners", "Corners"), ("foulsCommitted", "Fouls"), ("offsides", "Offsides"),
        ("yellowCards", "Yellow cards"), ("redCards", "Red cards"), ("saves", "Saves"),
        ("totalPasses", "Passes"), ("accuratePasses", "Accurate passes"),
    ]

    public init(_ json: JSON) {
        match = Match(header: json["header"])
        let info = json["gameInfo"]
        if match.venue.isEmpty { match.venue = info["venue"]["fullName"].text }
        if match.city.isEmpty {
            match.city = [info["venue"]["address"]["city"].text, info["venue"]["address"]["country"].text].filter { !$0.isEmpty }.joined(separator: ", ")
        }
        attendance = info["attendance"].int.flatMap { $0 > 0 ? $0 : nil }
        referee = info["officials"].array.first { $0["position"]["name"].text == "Referee" }?["displayName"].text ?? ""
        let homeID = match.home.team.id
        events = json["keyEvents"].array.compactMap { MatchDetail.event($0, home: homeID) }
        stats = MatchDetail.stats(json["boxscore"]["teams"], home: homeID)
        lineups = ["home", "away"].compactMap { side in
            json["rosters"].array.first { $0["homeAway"].text == side }.map { MatchDetail.lineup($0) }
        }.filter { !$0.starters.isEmpty }
        if lineups.count != 2 { lineups = [] }
        if json["article"]["headline"].exists { article = News.espnList(JSON(["articles": [json["article"].raw]] as [String: Any]), teamID: "").first }
    }

    static func event(_ e: JSON, home: String) -> MatchEvent? {
        // The kicks of a shootout are not part of the match's story: its score says them.
        guard e["shootout"].bool != true else { return nil }
        let type = e["type"]["type"].text
        let kind: MatchEvent.Kind
        if type.contains("own-goal") { kind = .ownGoal }
        else if type.contains("penalty") { kind = e["scoringPlay"].bool == true ? .penalty : .missedPenalty }
        else if e["scoringPlay"].bool == true { kind = .goal }
        else if type.contains("red-card") { kind = type.contains("yellow") ? .secondYellow : .red }
        else if type.contains("yellow-card") { kind = .yellow }
        else if type == "substitution" { kind = .substitution }
        else { return nil }
        let people = e["participants"].array.map { $0["athlete"] }
        guard let first = people.first else { return nil }
        return MatchEvent(id: e["id"].text, kind: kind, minute: e["clock"]["displayValue"].text, home: e["team"]["id"].text == home,
                          player: first["displayName"].text, playerID: first["id"].text,
                          other: people.count > 1 ? people[1]["displayName"].text : "")
    }

    static func stats(_ teams: JSON, home: String) -> [MatchStat] {
        var figures: [[String: String]] = [[:], [:]]
        for team in teams.array {
            let index = team["team"]["id"].text == home ? 0 : 1
            for stat in team["statistics"].array { figures[index][stat["name"].text] = stat["displayValue"].text }
        }
        return shown.compactMap { name, label in
            guard let h = figures[0][name], let a = figures[1][name] else { return nil }
            let hv = Double(h) ?? 0, av = Double(a) ?? 0
            let percent = name == "possessionPct"
            func text(_ value: String) -> String { percent ? "\(Int((Double(value) ?? 0).rounded()))%" : value }
            return MatchStat(label: label, home: text(h), away: text(a), share: hv + av > 0 ? hv / (hv + av) : 0.5)
        }
    }

    static func lineup(_ r: JSON) -> Lineup {
        let t = r["team"]
        var lineup = Lineup(team: TeamRef(id: t["id"].text, abbr: t["abbreviation"].text, name: t["displayName"].text,
                                          logo: URL(string: t["logos"][0]["href"].text), color: t["color"].string,
                                          alternateColor: t["alternateColor"].string),
                            formation: r["formation"].text)
        let players = r["roster"].array.map { p -> LineupPlayer in
            var player = LineupPlayer(id: p["athlete"]["id"].text, name: p["athlete"]["displayName"].text, jersey: p["jersey"].text,
                                      pos: p["position"]["abbreviation"].text, starter: p["starter"].bool == true)
            player.place = Int(p["formationPlace"].text) ?? 0
            if player.pos == "SUB" { player.pos = "" }
            for play in p["plays"].array {
                let minute = play["clock"]["displayValue"].text
                if play["substitution"].bool == true {
                    if p["subbedIn"].bool == true, player.on.isEmpty { player.on = minute } else { player.off = minute }
                }
                if play["scoringPlay"].bool == true, play["ownGoal"].bool != true, play["didScore"].bool != false { player.goals += 1 }
                if play["yellowCard"].bool == true { player.yellow = true }
                if play["redCard"].bool == true { player.red = true }
            }
            return player
        }
        lineup.starters = players.filter(\.starter).sorted { $0.place < $1.place }
        let bench = players.filter { !$0.starter }
        lineup.bench = bench.filter { !$0.on.isEmpty } + bench.filter(\.on.isEmpty)
        return lineup
    }
}
