import Foundation
import LeagueKit
import NBAKit

/// The NCAA tournament as trees: 68 teams, of which eight play the First Four for the last four places,
/// then four regions of sixteen seeded 1 to 16, each played down to its champion, and the Final Four
/// between the four of them.
public struct MarchMadness: Hashable, Sendable {
    /// A region and its four rounds: the round of 64, the round of 32, the Sweet 16, the Elite 8.
    public struct Region: Identifiable, Hashable, Sendable {
        /// "East"
        public var name = ""
        public var tree = PlayoffTree()
        public var id: String { name }
    }

    /// What ESPN heads the note of each game of the tournament with.
    static let title = "NCAA Men's Basketball Championship"
    /// The first round of a region as the seeds make it, in the order of the tree: the winner of the
    /// first game plays the winner of the second, and so on.
    static let pairs = [(1, 16), (8, 9), (5, 12), (4, 13), (6, 11), (3, 14), (7, 10), (2, 15)]
    static let rounds = [("1st Round", "First Round"), ("2nd Round", "Second Round"), ("Sweet 16", "Sweet 16"), ("Elite 8", "Elite 8")]

    public var firstFour: [PlayoffSlot] = []
    public var regions: [Region] = []
    /// The two semifinals, then the championship game.
    public var finalFour = PlayoffTree()

    public var isEmpty: Bool { regions.isEmpty }
    public var champion: PlayoffTeam? { finalFour.champion }

    public static func isGame(_ game: Game) -> Bool { isGame(game.note) }
    public static func isGame(_ note: String) -> Bool { note.hasPrefix(title) }

    /// What a game's note says after the tournament's name: "East Region · 1st Round", "Final Four".
    public static func round(of game: Game) -> String { round(note: game.note) }
    public static func round(note: String) -> String {
        note.components(separatedBy: " - ").dropFirst().joined(separator: " · ")
    }

    static func parts(_ game: Game) -> [String] {
        Array(game.note.components(separatedBy: " - ").dropFirst())
    }

    /// `games`: those of a tournament, as ESPN notes them.
    public init(games: [Game]) {
        let games = games.filter(MarchMadness.isGame)
        func named(_ word: String, region: String? = nil) -> [Game] {
            games.filter { game in
                let parts = MarchMadness.parts(game)
                return parts.last == word && (region == nil || parts.first == "\(region!) Region")
            }
        }
        firstFour = named("First Four").map { MarchMadness.slot($0) }
        // The regions in the order ESPN first names them.
        var names: [String] = []
        for game in games {
            guard let first = MarchMadness.parts(game).first, first.hasSuffix(" Region") else { continue }
            let name = String(first.dropLast(7))
            if !names.contains(name) { names.append(name) }
        }
        regions = names.sorted().map { name in
            var slots: [PlayoffSlot] = MarchMadness.pairs.enumerated().map { index, pair in
                let game = named("1st Round", region: name).first { $0.away.rank == pair.0 || $0.home.rank == pair.0 || $0.away.rank == pair.1 || $0.home.rank == pair.1 }
                return game.map { MarchMadness.slot($0) } ?? PlayoffSlot(id: "\(name)-1-\(index)")
            }
            var rounds = [PlayoffRound(title: MarchMadness.rounds[0].1, slots: slots)]
            for (word, title) in MarchMadness.rounds.dropFirst() {
                slots = MarchMadness.next(slots, games: named(word, region: name), id: "\(name)-\(word)")
                rounds.append(PlayoffRound(title: title, slots: slots))
            }
            return Region(name: name, tree: PlayoffTree(rounds: rounds, champion: MarchMadness.fresh(slots.first?.winner)))
        }
        // The Final Four: each semifinal between two regions' champions, in ESPN's order.
        let semis = named("Final Four").map { MarchMadness.slot($0) }
        if !semis.isEmpty || !regions.isEmpty {
            var slots = semis
            while slots.count < 2 { slots.append(PlayoffSlot(id: "final-four-\(slots.count)")) }
            let final = MarchMadness.next(Array(slots.prefix(2)), games: named("National Championship"), id: "championship")
            finalFour = PlayoffTree(rounds: [PlayoffRound(title: "Final Four", slots: Array(slots.prefix(2))), PlayoffRound(title: "Championship", slots: final)],
                                    champion: MarchMadness.fresh(final.first?.winner))
        }
    }

    /// The next round of some slots: each game between the winners of two of them, where they stand.
    static func next(_ slots: [PlayoffSlot], games: [Game], id: String) -> [PlayoffSlot] {
        stride(from: 0, to: slots.count - 1, by: 2).map { index in
            let above = slots[index], below = slots[index + 1]
            let upper = Set([above.top?.id, above.bottom?.id].compactMap { $0 })
            let both = upper.union([below.top?.id, below.bottom?.id].compactMap { $0 })
            if let game = games.first(where: { both.contains($0.away.team.id) || both.contains($0.home.team.id) }) {
                return slot(game, first: upper)
            }
            return PlayoffSlot(id: "\(id)-\(index / 2)", top: fresh(above.winner), bottom: fresh(below.winner))
        }
    }

    /// A game as a slot: the better seed on top, or the team that comes from the slot above.
    static func slot(_ game: Game, first: Set<String> = []) -> PlayoffSlot {
        func team(_ side: Side, _ other: Side) -> PlayoffTeam? {
            guard !side.team.id.isEmpty, side.team.abbr != "TBD", !side.team.id.hasPrefix("-") else { return nil }
            let won = game.state == .post && (side.score ?? 0) > (other.score ?? 0)
            return PlayoffTeam(id: side.team.id, abbr: side.team.abbr, logo: side.team.logo, seed: side.rank ?? 0,
                               figure: game.state != .pre ? side.score.map(String.init) ?? "" : "", won: won, lost: game.state == .post && !won)
        }
        var top = team(game.home, game.away), bottom = team(game.away, game.home)
        if let a = top, let b = bottom {
            let swap = first.isEmpty ? (b.seed > 0 && (a.seed == 0 || b.seed < a.seed)) : (first.contains(b.id) && !first.contains(a.id))
            if swap { (top, bottom) = (b, a) }
        } else if top == nil {
            (top, bottom) = (bottom, nil)
        }
        return PlayoffSlot(id: game.id, top: top, bottom: bottom, game: game.id, date: game.timeValid ? game.date : nil, state: game.state,
                           detail: game.state == .pre ? "" : game.detail)
    }

    /// A team as it stands before its next game: no score beside it.
    static func fresh(_ team: PlayoffTeam?) -> PlayoffTeam? {
        guard var team else { return nil }
        (team.figure, team.won, team.lost) = ("", false, false)
        return team
    }
}
