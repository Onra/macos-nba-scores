import Foundation
import NBAKit

/// A figure of a player's season, with his rank in the league: "929", "Rec. Yards", "11th".
public struct AthleteHighlight: Identifiable, Hashable, Codable, Sendable {
    public var label = ""
    public var value = ""
    public var rank = ""
    public var id: String { label }
}

/// A season of a player in one of his tables.
public struct CareerLine: Identifiable, Hashable, Codable, Sendable {
    public var season = 0
    /// The team's ESPN id, for its logo, and its abbreviation.
    public var teamID = ""
    public var team = ""
    public var values: [String] = []
    public var id: String { "\(season)-\(teamID)" }

    public init(season: Int = 0, teamID: String = "", team: String = "", values: [String] = []) {
        self.season = season
        self.teamID = teamID
        self.team = team
        self.values = values
    }
}

/// One table of a player's career: his passing, his rushing, his receiving…
public struct CareerTable: Identifiable, Hashable, Codable, Sendable {
    public var name = ""
    public var title = ""
    public var labels: [String] = []
    public var seasons: [CareerLine] = []
    public var totals: [String] = []
    public var id: String { name }
}

/// A game of a player's season.
public struct AthleteGame: Identifiable, Hashable, Codable, Sendable {
    public var id = ""
    public var week = 0
    public var date: Date?
    public var atHome = false
    public var opp = ""
    public var oppLogo: URL?
    /// "W", "L", "T"
    public var result = ""
    /// "10-9"
    public var score = ""
    public var values: [String] = []
}

public struct AthleteAward: Identifiable, Hashable, Codable, Sendable {
    public var name = ""
    /// "2022", or "2021, 2023"
    public var seasons: [String] = []
    public var id: String { name }
}

/// A player's card: who he is, his season, his games, his career.
public struct AthleteCard: Hashable, Codable, Sendable {
    public var id = ""
    public var name = ""
    public var jersey = ""
    public var pos = ""
    public var position = ""
    public var teamID = ""
    public var team = ""
    public var headshot: URL?
    public var age: Int?
    public var height = ""
    public var weight = ""
    public var birthplace = ""
    public var college = ""
    /// "2020: Rd 1, Pk 22 (MIN)"
    public var draft = ""
    /// "7th Season"
    public var experience = ""
    /// "Active", "Questionable", "Injured Reserve"
    public var status = ""
    public var active = true
    /// "2026 regular season stats"
    public var highlightsTitle = ""
    public var highlights: [AthleteHighlight] = []
    public var career: [CareerTable] = []
    public var logLabels: [String] = []
    public var log: [AthleteGame] = []
    public var awards: [AthleteAward] = []
    /// The pay of each season under contract, newest first, where ESPN has it: the NFL.
    public var salaries: [Salary]?

    public init() {}

    /// From ESPN's four answers about an athlete. `teams`: today's teams, to name those of his career.
    public init(id: String, bio: JSON, overview: JSON?, stats: JSON?, gamelog: JSON?) {
        let a = bio["athlete"]
        self.id = a["id"].string ?? id
        name = a["displayName"].text
        jersey = a["jersey"].text
        pos = a["position"]["abbreviation"].text
        position = a["position"]["displayName"].text
        teamID = a["team"]["id"].text
        team = a["team"]["displayName"].text
        headshot = URL(string: a["headshot"]["href"].text)
        age = a["age"].int
        height = a["displayHeight"].text
        weight = a["displayWeight"].text
        birthplace = a["displayBirthPlace"].text
        college = a["college"]["name"].text
        draft = a["displayDraft"].text
        experience = a["displayExperience"].text
        active = a["active"].bool != false
        status = a["injuries"][0]["status"].string ?? a["status"]["name"].text
        highlightsTitle = a["statsSummary"]["displayName"].text
        highlights = a["statsSummary"]["statistics"].array.map {
            AthleteHighlight(label: $0["shortDisplayName"].string ?? $0["displayName"].text, value: $0["displayValue"].text,
                         rank: $0["rankDisplayValue"].text)
        }
        awards = (overview?["awards"].array ?? []).map {
            AthleteAward(name: $0["name"].text.replacingOccurrences(of: "NFL ", with: ""), seasons: $0["seasons"].array.map(\.text))
        }

        // The tables that say something of him: a receiver has thrown a pass or two, not kicked a field goal.
        let slugs = stats?["teams"].raw as? [String: Any] ?? [:]
        career = Array((stats?["categories"].array ?? []).compactMap { category -> CareerTable? in
            let totals = category["totals"].array.map(\.text)
            guard AthleteCard.meaningful(totals) else { return nil }
            let seasons = category["statistics"].array.map { line in
                let team = JSON(slugs[line["teamSlug"].text])
                return CareerLine(season: line["season"]["year"].int ?? 0, teamID: line["teamId"].text,
                                     team: team["abbreviation"].text, values: line["stats"].array.map(\.text))
            }
            return CareerTable(name: category["name"].text, title: category["displayName"].text,
                                  labels: category["labels"].array.map { $0.text.trimmingCharacters(in: .whitespacesAndNewlines) },
                                  seasons: seasons, totals: totals)
        }.prefix(3))

        logLabels = gamelog?["labels"].array.map(\.text) ?? []
        let events = gamelog?["events"] ?? JSON(nil)
        let regular = gamelog?["seasonTypes"].array.first { $0["displayName"].text.contains("Regular") } ?? gamelog?["seasonTypes"][0]
        log = (regular?["categories"][0]["events"].array ?? []).map { line in
            let e = events[line["eventId"].text]
            return AthleteGame(id: line["eventId"].text, week: e["week"].int ?? 0, date: Game.tipoff(e["gameDate"].text),
                              atHome: e["atVs"].text != "@", opp: e["opponent"]["abbreviation"].text,
                              oppLogo: URL(string: e["opponent"]["logo"].text), result: e["gameResult"].text,
                              score: e["score"].text, values: line["stats"].array.map(\.text))
        }
        .sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
    }

    /// Whether a line of totals holds anything but games played and zeros.
    static func meaningful(_ totals: [String]) -> Bool {
        totals.dropFirst().contains { value in
            let digits = value.filter { $0.isNumber }
            return !digits.isEmpty && digits.contains { $0 != "0" }
        }
    }

    /// The sum of his contracts, for a league whose seasons are named by the year they start.
    public func earnings(now: Date = Date()) -> Earnings? {
        let clock = PayClock.nfl(now: now)
        return Earnings.sum((salaries ?? []).map { Earnings.Year(year: $0.year, label: $0.season, amount: $0.amount) },
                            current: clock.season, played: clock.played)
    }

    /// Newest first: the seasons to come, this season in bold, then the past.
    public func salaryRows(now: Date = Date()) -> [SalaryRow] {
        let current = PayClock.nfl(now: now).season
        return (salaries ?? []).filter { $0.amount > 0 }.map {
            SalaryRow(season: $0.season, team: $0.team, amount: Format.money($0.amount), current: $0.year == current)
        }
    }

    /// "#18 · WR"
    public var tag: String {
        [jersey.isEmpty ? "" : "#\(jersey)", pos].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}
