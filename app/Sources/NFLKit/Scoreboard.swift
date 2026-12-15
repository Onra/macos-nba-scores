import Foundation
import NBAKit

/// Where a game being played stands: who has the ball, and what it has to do with it.
public struct Situation: Hashable, Sendable {
    /// ESPN's id of the team that has the ball; "" between two drives.
    public var possession = ""
    /// "2nd & 7 at KC 34"
    public var downDistance = ""
    /// The offence is inside the other team's 20 yards.
    public var redZone = false
    public var lastPlay = ""
    public var awayTimeouts: Int?
    public var homeTimeouts: Int?

    public init() {}

    init?(_ json: JSON) {
        guard json.exists else { return nil }
        possession = json["possession"].text
        downDistance = json["downDistanceText"].string ?? json["shortDownDistanceText"].text
        redZone = json["isRedZone"].bool == true
        lastPlay = json["lastPlay"]["text"].text
        awayTimeouts = json["awayTimeouts"].int
        homeTimeouts = json["homeTimeouts"].int
    }
}

/// A game of the NFL: what every game has (the teams, the score, the status), and what football adds.
public struct NFLGame: Identifiable, Hashable, Sendable {
    public var game = Game()
    /// The season, by the year it starts.
    public var season = 0
    public var week = 0
    /// Played away from both teams' stadiums: London, Munich, the Super Bowl.
    public var neutral = false
    /// Under a roof: the weather does not count.
    public var indoor = false
    /// "Mostly clear", and the temperature in Fahrenheit, before the game.
    public var weather = ""
    public var temperature: Int?
    /// While the game is played.
    public var situation: Situation?
    /// The title of the recap, once it is over.
    public var headline = ""

    public var id: String { game.id }

    public init() {}

    public init(_ e: JSON) {
        game = Game(e)
        let comp = e["competitions"][0]
        season = e["season"]["year"].int ?? 0
        week = e["week"]["number"].int ?? 0
        neutral = comp["neutralSite"].bool == true
        indoor = comp["venue"]["indoor"].bool == true
        weather = e["weather"]["displayValue"].text
        temperature = e["weather"]["temperature"].int ?? e["weather"]["highTemperature"].int
        situation = game.state == .live ? Situation(comp["situation"]) : nil
        headline = comp["headlines"][0]["shortLinkText"].text
        // A playoff game is named by its round, and a game abroad by where it is played.
        if game.note.isEmpty { game.note = comp["notes"][0]["headline"].text }
    }

    /// The night the whole league watches, when the game is one: "Thursday Night Football".
    /// The days and the hours are the East Coast's: a Sunday game that kicks off at 8:20 pm there.
    public var primeTime: String? {
        guard game.timeValid, game.seasonType == 2 else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = NFLWeek.eastern
        guard calendar.component(.hour, from: game.date) >= 19 else { return nil }
        switch calendar.component(.weekday, from: game.date) {
        case 1: return "Sunday Night Football"
        case 2: return "Monday Night Football"
        case 5: return "Thursday Night Football"
        default: return nil
        }
    }

    /// The day the game is played on, by the clock of `zone`: what the games of a week are grouped by.
    public func day(in zone: TimeZone = .current) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        return calendar.startOfDay(for: game.date)
    }
}

/// One answer of ESPN's scoreboard: the games of a week, and with no week asked, which week it is.
public struct NFLScoreboard: Sendable {
    /// The season, by the year it starts.
    public var season = 0
    public var seasonType = 0
    public var week = 0
    /// The weeks of the season.
    public var weeks: [NFLWeek] = []
    public var games: [NFLGame] = []
    /// The teams that do not play this week.
    public var byes: [TeamRef] = []

    public init(_ json: JSON) {
        season = json["season"]["year"].int ?? 0
        seasonType = json["season"]["type"].int ?? 0
        week = json["week"]["number"].int ?? 0
        weeks = NFLWeek.calendar(json)
        games = json["events"].array.map { NFLGame($0) }.sorted { ($0.game.date, $0.id) < ($1.game.date, $1.id) }
        byes = json["week"]["teamsOnBye"].array.map { t in
            TeamRef(id: t["id"].text, abbr: t["abbreviation"].text, name: t["displayName"].text,
                    shortName: t["shortDisplayName"].string, logo: URL(string: t["logo"].text))
        }
    }

    /// The id of the week the answer is for.
    public var weekID: String { "\(season)-\(seasonType)-\(week)" }
}

public extension [NFLGame] {
    var liveCount: Int { count { $0.game.state == .live } }
    /// A finished week never changes.
    var allFinal: Bool { !isEmpty && allSatisfy { $0.game.state == .post } }

    /// The games day by day, in the order they are played.
    func byDay(in zone: TimeZone = .current) -> [(day: Date, games: [NFLGame])] {
        var days: [(day: Date, games: [NFLGame])] = []
        for game in self {
            let day = game.day(in: zone)
            if let last = days.indices.last, days[last].day == day { days[last].games.append(game) } else { days.append((day, [game])) }
        }
        return days
    }
}

/// What makes a game to come stand out in the list of a week's games.
public enum Kickoff {
    /// "Top teams", "Toss-up", as for any game, and "Division" when the two teams share one: they meet
    /// twice a year, and those games weigh most in the standings.
    public static func reasons(_ game: NFLGame, divisions: [String: String]) -> [String] {
        var reasons = Tonight.reasons(game.game)
        guard game.game.state == .pre, game.game.statusName == "STATUS_SCHEDULED" else { return reasons }
        if let away = divisions[game.game.away.team.id], away == divisions[game.game.home.team.id] {
            reasons.append("Division")
        }
        return reasons
    }
}

/// A round of the playoffs and its games.
public struct NFLRound: Identifiable, Hashable, Sendable {
    /// "Wild Card", "Divisional Round", "Conference Championships", "Super Bowl"
    public var label = ""
    public var games: [NFLGame] = []
    public var id: String { label }

    /// The rounds of a postseason, from the scoreboards of its weeks by number. The week of the Pro Bowl,
    /// which is not a round, is left out.
    static func rounds(_ boards: [Int: NFLScoreboard]) -> [NFLRound] {
        let fallback = [1: "Wild Card", 2: "Divisional Round", 3: "Conference Championships"]
        return boards.keys.sorted().compactMap { number in
            guard let board = boards[number] else { return nil }
            let named = board.weeks.first { $0.type == 3 && $0.number == number }?.label
            let games = board.games.filter { !$0.game.note.contains("Pro Bowl") && !["AFC", "NFC"].contains($0.game.home.team.abbr) }
            guard let label = named ?? fallback[number] ?? (games.isEmpty ? nil : "Super Bowl"), !label.contains("Pro Bowl") else { return nil }
            // A week past the Super Bowl of a calendar that has no such week.
            if games.isEmpty, named == nil { return nil }
            return NFLRound(label: label, games: games)
        }
    }
}
