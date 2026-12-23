import Foundation
import LeagueKit
import NBAKit

/// A round of the Champions League, in the order they are played. ESPN names them in the season of a match.
public enum Round: String, Codable, CaseIterable, Sendable, Comparable {
    case league = "league-phase"
    case playoffs = "knockout-round-playoffs"
    case roundOf16 = "round-of-16"
    case quarterfinals
    case semifinals
    case final

    public var title: String {
        switch self {
        case .league: "League phase"
        case .playoffs: "Knockout play-offs"
        case .roundOf16: "Round of 16"
        case .quarterfinals: "Quarter-finals"
        case .semifinals: "Semi-finals"
        case .final: "Final"
        }
    }

    /// Whether a team goes out of it.
    public var knockout: Bool { self != .league }

    var order: Int { Round.allCases.firstIndex(of: self) ?? 0 }
    public static func < (a: Round, b: Round) -> Bool { a.order < b.order }

    /// From what a game summary says of its season: "2025-26 UEFA Champions League, Round of 16".
    init(name: String) {
        let name = name.lowercased()
        self = if name.contains("playoff") { .playoffs }
        else if name.contains("16") { .roundOf16 }
        else if name.contains("quarter") { .quarterfinals }
        else if name.contains("semi") { .semifinals }
        else if name.contains("final") { .final }
        else { .league }
    }
}

/// One team in one match.
public struct MatchSide: Hashable, Codable, Sendable {
    public var team = TeamRef()
    public var score: Int?
    /// The penalties scored in a shootout.
    public var shootout: Int?
    /// The goals over the two legs of a tie, which ESPN gives with the second leg.
    public var aggregate: Int?
    public var winner = false
    /// Goes through to the next round: said with the second leg.
    public var advances = false
    /// Wins, draws, losses in the league phase: "4-1-1".
    public var record = ""

    public init() {}

    init(_ c: JSON) {
        let t = c["team"]
        team = TeamRef(id: t["id"].text, abbr: t["abbreviation"].text, name: t["displayName"].text,
                       shortName: t["shortDisplayName"].string, logo: URL(string: t["logo"].string ?? t["logos"][0]["href"].text),
                       color: t["color"].string, alternateColor: t["alternateColor"].string)
        // The scoreboard writes a score as a string, a team's schedule as an object.
        score = c["score"]["value"].int ?? c["score"].int
        shootout = c["shootoutScore"].int
        aggregate = c["aggregateScore"].int
        winner = c["winner"].bool == true
        advances = c["advance"].bool == true
        let records = c["records"].exists ? c["records"] : c["record"]
        record = records.array.first { $0["type"].text == "total" }?["summary"].text ?? ""
    }
}

/// A match, as the scores list it. In football the home team is named first.
public struct Match: Identifiable, Hashable, Codable, Sendable {
    public var id = ""
    public var date: Date?
    public var timeValid = true
    /// "pre", "in", "post"
    public var state = "pre"
    /// ESPN's name of where the match is: "STATUS_SCHEDULED", "STATUS_FINAL_PEN".
    public var statusName = ""
    /// "FT", "HT", "67'", "AET", "FT-Pens"
    public var detail = ""
    public var round = Round.league
    /// 1 or 2 in a tie of two legs.
    public var leg: Int?
    /// What ESPN says of the match in its tie: "2nd Leg - Arsenal advance 2-1 on aggregate".
    public var note = ""
    public var venue = ""
    public var city = ""
    public var home = MatchSide()
    public var away = MatchSide()

    public init() {}

    /// An event of ESPN's scoreboard.
    public init(_ e: JSON) {
        let comp = e["competitions"][0]
        self.init(competition: comp, status: e["status"].exists ? e["status"] : comp["status"])
        id = e["id"].text
        date = Game.tipoff(e["date"].text)
        round = Round(rawValue: e["season"]["slug"].text) ?? Round(name: e["season"]["slug"].text)
    }

    /// The top of a game summary.
    public init(header: JSON) {
        let comp = header["competitions"][0]
        self.init(competition: comp, status: comp["status"])
        id = header["id"].string ?? comp["id"].text
        date = Game.tipoff(comp["date"].text)
        round = Round(name: header["season"]["name"].text.split(separator: ",").dropFirst().joined())
    }

    private init(competition comp: JSON, status: JSON) {
        for c in comp["competitors"].array {
            if c["homeAway"].text == "home" { home = MatchSide(c) } else { away = MatchSide(c) }
        }
        timeValid = comp["timeValid"].bool != false
        state = status["type"]["state"].string ?? "pre"
        statusName = status["type"]["name"].text
        detail = status["type"]["shortDetail"].string ?? status["type"]["detail"].text
        // While a match is played the minute is the detail: "67'".
        if state == "in", let clock = status["displayClock"].string, !clock.isEmpty, detail.isEmpty { detail = clock }
        leg = comp["leg"]["value"].int
        note = comp["notes"][0]["headline"].text
        venue = comp["venue"]["fullName"].text
        city = [comp["venue"]["address"]["city"].text, comp["venue"]["address"]["country"].text].filter { !$0.isEmpty }.joined(separator: ", ")
    }

    /// The day the scores file the match under, as ESPN names its days.
    public var day: String { date.map { GameDay.eastern($0) } ?? "" }

    public var live: Bool { state == "in" }
    public var over: Bool { state == "post" }

    /// Settled by a penalty shootout.
    public var onPenalties: Bool { home.shootout != nil && away.shootout != nil && (home.shootout ?? 0) + (away.shootout ?? 0) > 0 }

    /// The side that won the match, penalties counted; none for a draw or a match not over.
    public var winner: MatchSide? {
        guard over else { return nil }
        if let h = home.score, let a = away.score, h != a { return h > a ? home : away }
        if onPenalties, let h = home.shootout, let a = away.shootout, h != a { return h > a ? home : away }
        return home.winner ? home : away.winner ? away : nil
    }

    /// "W", "D" or "L" for a team once the match is over. A match lost on penalties was drawn.
    public func result(for team: String) -> String {
        guard over, let h = home.score, let a = away.score else { return "" }
        if h == a { return "D" }
        return (h > a) == (home.team.id == team) ? "W" : "L"
    }

    /// The round, and the leg in a tie: "Round of 16 · 2nd leg".
    public var stage: String {
        [round.title, leg.map { $0 == 1 ? "1st leg" : "2nd leg" } ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// What decided the tie or the final, without the leg: "Arsenal advance 2-1 on aggregate".
    public var outcome: String {
        let parts = note.components(separatedBy: " - ")
        let last = parts.last ?? ""
        return last.lowercased().hasSuffix("leg") ? "" : last
    }
}

/// One answer of ESPN's scoreboard.
public struct MatchBoard: Sendable {
    /// The day ESPN reports for now; empty when a day was asked.
    public var day = ""
    /// The season, by the year it starts.
    public var season = 0
    public var matches: [Match] = []

    public init(_ json: JSON) {
        day = GameDay.key(fromISO: json["day"]["date"].text)
        season = json["leagues"][0]["season"]["year"].int ?? json["season"]["year"].int ?? 0
        matches = json["events"].array.map { Match($0) }.sorted { ($0.date ?? .distantFuture, $0.id) < ($1.date ?? .distantFuture, $1.id) }
    }
}

/// Two teams over a round: two legs, or the final.
public struct Tie: Identifiable, Hashable, Sendable {
    public var round = Round.final
    /// The home team of the first leg.
    public var first = TeamRef()
    public var second = TeamRef()
    public var legs: [Match] = []
    /// The goals of each over the legs played.
    public var firstGoals: Int?
    public var secondGoals: Int?
    /// The penalties of each, when the tie went that far.
    public var firstPenalties: Int?
    public var secondPenalties: Int?
    /// ESPN's id of the team that went through.
    public var winner: String?

    public var id: String { "\(round.rawValue)-\(first.id)-\(second.id)" }
    public var live: Bool { legs.contains(where: \.live) }
}

public struct KnockoutRound: Identifiable, Hashable, Sendable {
    public var round: Round
    public var ties: [Tie]
    public var id: String { round.rawValue }
}

public enum Knockout {
    /// The ties of each knockout round of a season, from its matches: the rounds in the order they are
    /// played, a round's ties in the order of their first legs.
    public static func rounds(_ matches: [Match]) -> [KnockoutRound] {
        Round.allCases.filter(\.knockout).compactMap { round in
            let played = matches.filter { $0.round == round && !$0.home.team.id.isEmpty && !$0.away.team.id.isEmpty }
                .sorted { ($0.date ?? .distantFuture, $0.id) < ($1.date ?? .distantFuture, $1.id) }
            var order: [String] = []
            var legs: [String: [Match]] = [:]
            for match in played {
                let key = [match.home.team.id, match.away.team.id].sorted().joined(separator: "-")
                if legs[key] == nil { order.append(key) }
                legs[key, default: []].append(match)
            }
            let ties = order.compactMap { legs[$0] }.map { tie(round, $0) }
            return ties.isEmpty ? nil : KnockoutRound(round: round, ties: ties)
        }
    }

    /// The rounds of the tree, from the round of 16 to the final.
    public static let treeRounds: [Round] = [.roundOf16, .quarterfinals, .semifinals, .final]

    /// The ties from the round of 16 on as a tree: eight places, four, two and one, the tie at place `i`
    /// of a round sending its winner to place `i / 2` of the next. A place nobody is known for is nil; no
    /// tree before the round of 16 is drawn.
    ///
    /// ESPN does not give the draw, so the places come from who met whom in the rounds after. Where the
    /// next round is not known yet, the round of 16 is laid out as UEFA pairs the places of the league
    /// phase (`ranks`, by team id): 1-2 with 7-8, 5-6 with 3-4. Which of the two clubs of a pair the draw
    /// put on which side is not known then.
    public static func tree(_ rounds: [KnockoutRound], ranks: [String: Int] = [:]) -> [[Tie?]]? {
        let known = Dictionary(rounds.map { ($0.round, $0.ties) }, uniquingKeysWith: { a, _ in a })
        guard known[.roundOf16]?.isEmpty == false else { return nil }
        var tree: [[Tie?]] = treeRounds.indices.map { Array(repeating: nil, count: 1 << (treeRounds.count - 1 - $0)) }
        for level in treeRounds.indices.reversed() {
            var left = known[treeRounds[level]] ?? []
            // Under a tie that is placed, the two ties its teams came out of.
            if level + 1 < treeRounds.count {
                for (place, parent) in tree[level + 1].enumerated() {
                    guard let parent else { continue }
                    for (offset, team) in [parent.first.id, parent.second.id].enumerated() {
                        guard let at = left.firstIndex(where: { $0.first.id == team || $0.second.id == team }) else { continue }
                        tree[level][2 * place + offset] = left.remove(at: at)
                    }
                }
            }
            // The others go where there is room, in the order of the draw's pairs when the ranks say it.
            if level == 0, !ranks.isEmpty { left = seeded(left, ranks: ranks) }
            for tie in left {
                guard let free = tree[level].firstIndex(where: { $0 == nil }) else { break }
                tree[level][free] = tie
            }
        }
        return tree
    }

    /// The ties of the round of 16 down a tree: those of the clubs ranked 1-2, 7-8, 5-6 then 3-4, twice.
    static func seeded(_ ties: [Tie], ranks: [String: Int]) -> [Tie] {
        func seed(_ tie: Tie) -> Int { min(ranks[tie.first.id] ?? 99, ranks[tie.second.id] ?? 99) }
        let order = [0, 3, 2, 1]
        var sides: [[Tie]] = [[], []]
        var rest: [Tie] = []
        for pair in order {
            let both = ties.filter { (seed($0) - 1) / 2 == pair && seed($0) <= 8 }.sorted { seed($0) < seed($1) }
            guard both.count == 2 else { return ties }
            sides[0].append(both[0])
            sides[1].append(both[1])
        }
        rest = ties.filter { seed($0) > 8 }
        return sides[0] + sides[1] + rest
    }

    static func tie(_ round: Round, _ legs: [Match]) -> Tie {
        var tie = Tie(round: round, first: legs[0].home.team, second: legs[0].away.team, legs: legs)
        func side(_ match: Match, _ team: String) -> MatchSide { match.home.team.id == team ? match.home : match.away }
        let started = legs.filter { $0.state != "pre" }
        if !started.isEmpty {
            tie.firstGoals = started.reduce(0) { $0 + (side($1, tie.first.id).score ?? 0) }
            tie.secondGoals = started.reduce(0) { $0 + (side($1, tie.second.id).score ?? 0) }
        }
        if let shootout = legs.last(where: \.onPenalties) {
            tie.firstPenalties = side(shootout, tie.first.id).shootout
            tie.secondPenalties = side(shootout, tie.second.id).shootout
        }
        guard let last = legs.last, last.over, legs.count == 2 || round == .final else { return tie }
        // ESPN says who goes through with the second leg; a final has a winner.
        if last.home.advances { tie.winner = last.home.team.id }
        else if last.away.advances { tie.winner = last.away.team.id }
        else if let f = tie.firstPenalties, let s = tie.secondPenalties, f != s { tie.winner = f > s ? tie.first.id : tie.second.id }
        else if let f = tie.firstGoals, let s = tie.secondGoals, f != s { tie.winner = f > s ? tie.first.id : tie.second.id }
        else { tie.winner = last.winner?.team.id }
        return tie
    }
}
