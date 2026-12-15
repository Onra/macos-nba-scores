import Foundation
import LeagueKit
import NBAKit

/// A goal: who scored, who helped, and where the game stood.
public struct Goal: Identifiable, Hashable, Sendable {
    public var id = ""
    public var teamID = ""
    public var period = 0
    public var clock = ""
    /// ESPN's id of the scorer, and his name.
    public var athlete = ""
    public var scorer = ""
    public var assists: [String] = []
    /// "PP" on the power play, "SH" a man down; empty at even strength.
    public var strength = ""
    public var awayScore = 0
    public var homeScore = 0

    /// "1st 2:56", "OT 1:12"
    public var when: String { "\(NHLBox.periodName(period)) \(clock)" }
}

/// A figure of the game for both teams: "Shots", 24, 31.
public struct NHLTeamStat: Identifiable, Hashable, Sendable {
    public var label = ""
    public var away = ""
    public var home = ""
    public var id: String { label }
}

/// One team's side of a game.
public struct NHLTeamBox: Sendable {
    public var side = Side()
    public var forwards = BoxTable()
    public var defense = BoxTable()
    public var goalies = BoxTable()
}

/// A game in full, from ESPN's summary: the goals period by period, the figures of the two teams, their
/// skaters and their goalies, and before the puck drops what there is to know.
public struct NHLBox: Identifiable, Sendable {
    public var id = ""
    public var state = Game.State.pre
    public var detail = ""
    public var date: Date?
    public var timeValid = true
    /// The season, by the year it ends.
    public var season = 0
    public var seasonType = 0
    /// The away team, then the home team.
    public var teams = [NHLTeamBox(), NHLTeamBox()]
    /// "1", "2", "3", "OT", "SO"
    public var periods: [String] = []
    public var venue = ""
    public var city = ""
    public var attendance: Int?
    public var network = ""
    /// The round and the game of a playoff series.
    public var note = ""
    public var win: Goalie?
    public var loss: Goalie?
    public var goals: [Goal] = []
    public var stats: [NHLTeamStat] = []
    public var preview: GamePreview?
    /// ESPN's own article about the game: a preview before it, a recap after.
    public var article: Article?

    /// The columns of the skaters and of the goalies that are shown, among those ESPN sends.
    static let skaters = ["G", "A", "+/-", "S", "HT", "BS", "PIM", "TOI"]
    static let goalies = ["SA", "GA", "SV", "SV%", "TOI"]
    /// The figures of the two teams worth a line, in the order they are read.
    static let shown: [(name: String, label: String)] = [
        ("shotsTotal", "Shots"), ("powerPlay", "Power play"), ("faceoffPercent", "Faceoffs won %"), ("hits", "Hits"),
        ("blockedShots", "Blocked shots"), ("takeaways", "Takeaways"), ("giveaways", "Giveaways"), ("penaltyMinutes", "Penalty minutes"),
    ]
    /// The figures for which the lower is the better.
    public static let lowerIsBetter: Set<String> = ["Giveaways", "Penalty minutes"]

    public var away: Side { teams[0].side }
    public var home: Side { teams[1].side }

    public init() {}

    public init(_ json: JSON) {
        let header = json["header"], comp = header["competitions"][0], type = comp["status"]["type"]
        id = header["id"].text
        state = Game.State(rawValue: type["state"].text) ?? .pre
        detail = type["shortDetail"].text
        date = Game.tipoff(comp["date"].text)
        timeValid = header["timeValid"].bool != false
        season = header["season"]["year"].int ?? 0
        seasonType = header["season"]["type"].int ?? 0
        for c in comp["competitors"].array { teams[c["homeAway"].text == "home" ? 1 : 0].side = Side(c) }
        let count = max(away.lines.count, home.lines.count, state == .pre ? 0 : 3)
        periods = (1...max(count, 1)).prefix(count).map { NHLBox.periodName($0, shootout: detail.contains("SO") && $0 == count && count > 3) }
        let info = json["gameInfo"], place = info["venue"]
        venue = place["fullName"].text
        city = [place["address"]["city"].text, place["address"]["state"].text].filter { !$0.isEmpty }.joined(separator: ", ")
        attendance = info["attendance"].int.flatMap { $0 > 0 ? $0 : nil }
        network = comp["broadcasts"][0]["media"]["shortName"].text
        note = comp["notes"][0]["headline"].string ?? comp["series"].array.first { $0["type"].text == "playoff" }?["summary"].text ?? ""
        for featured in comp["status"]["featuredAthletes"].array {
            switch featured["name"].text {
            case "winningGoalie": win = Goalie(featured)
            case "losingGoalie": loss = Goalie(featured)
            default: break
            }
        }

        for team in json["boxscore"]["players"].array {
            let index = team["team"]["id"].text == home.team.id ? 1 : 0
            for group in team["statistics"].array {
                let labels = group["labels"].array.map(\.text)
                let goalies = group["name"].text == "goalies"
                let shown = (goalies ? NHLBox.goalies : NHLBox.skaters).filter(labels.contains)
                let columns = shown.compactMap { labels.firstIndex(of: $0) }
                let lines = group["athletes"].array.map { line in
                    let values = line["stats"].array.map(\.text)
                    return BoxLine(athlete: line["athlete"]["id"].text,
                                   name: line["athlete"]["shortName"].string ?? line["athlete"]["displayName"].text,
                                   pos: line["athlete"]["position"]["abbreviation"].text,
                                   values: columns.map { $0 < values.count ? values[$0] : "" })
                }
                let table = BoxTable(labels: shown, lines: lines)
                switch group["name"].text {
                case "forwards": teams[index].forwards = table
                case "defenses": teams[index].defense = table
                case "goalies": teams[index].goalies = table
                default: break
                }
            }
        }
        if state != .pre {
            var figures: [String: [String: String]] = [:]
            for team in json["boxscore"]["teams"].array {
                var values: [String: String] = [:]
                for stat in team["statistics"].array { values[stat["name"].text] = stat["displayValue"].text }
                // The power play reads as goals out of chances.
                if let scored = values["powerPlayGoals"], let chances = values["powerPlayOpportunities"] { values["powerPlay"] = "\(scored)/\(chances)" }
                figures[team["team"]["id"].text] = values
            }
            stats = NHLBox.shown.compactMap { stat in
                guard let a = figures[away.team.id]?[stat.name], let h = figures[home.team.id]?[stat.name] else { return nil }
                return NHLTeamStat(label: stat.label, away: a, home: h)
            }
        }

        goals = json["plays"].array.filter { $0["scoringPlay"].bool == true }.map { play in
            let people = play["participants"].array
            let scorer = people.first { $0["type"].text == "scorer" }?["athlete"]
            let strength = play["strength"]["text"].string ?? play["strength"]["abbreviation"].text
            return Goal(id: play["id"].text, teamID: play["team"]["id"].text, period: play["period"]["number"].int ?? 0,
                        clock: play["clock"]["displayValue"].text, athlete: scorer?["id"].text ?? "",
                        scorer: scorer?["displayName"].string ?? play["text"].text,
                        assists: people.filter { $0["type"].text == "assister" }.map { $0["athlete"]["shortName"].string ?? $0["athlete"]["displayName"].text },
                        strength: strength.localizedCaseInsensitiveContains("power") ? "PP" : strength.localizedCaseInsensitiveContains("short") ? "SH" : "",
                        awayScore: play["awayScore"].int ?? 0, homeScore: play["homeScore"].int ?? 0)
        }
        article = News.espn(json["article"])
        if state == .pre {
            let preview = GamePreview(json, away: away, home: home)
            if !preview.isEmpty { self.preview = preview }
        }
    }

    /// 1 -> "1st", 4 -> "OT", 5 -> "2OT"; the last period of a game that went to a shootout is "SO".
    public static func periodName(_ period: Int, shootout: Bool = false) -> String {
        if shootout { return "SO" }
        switch period {
        case 1: return "1st"
        case 2: return "2nd"
        case 3: return "3rd"
        case 4: return "OT"
        default: return "\(period - 3)OT"
        }
    }
}
