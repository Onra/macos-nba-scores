import Foundation
import NBAKit

/// A team in a tie of the playoffs.
public struct PlayoffTeam: Hashable, Sendable {
    /// ESPN's id of the team.
    public var id = ""
    public var abbr = ""
    public var logo: URL?
    public var seed = 0
    /// Its score in the game, or its wins in the series; empty before it is played.
    public var figure = ""
    public var won = false
    public var lost = false

    public init(id: String = "", abbr: String = "", logo: URL? = nil, seed: Int = 0, figure: String = "", won: Bool = false, lost: Bool = false) {
        self.id = id
        self.abbr = abbr
        self.logo = logo
        self.seed = seed
        self.figure = figure
        self.won = won
        self.lost = lost
    }
}

/// A place in the tree of the playoffs: a game, a series, or the rest of a team that skips a round.
public struct PlayoffSlot: Identifiable, Hashable, Sendable {
    public var id = ""
    /// The team that hosts, or the better seed; nil until it is known.
    public var top: PlayoffTeam?
    public var bottom: PlayoffTeam?
    /// The top team skips this round: there is no bottom team.
    public var bye = false
    /// ESPN's id of the game, or of the game of the series to open: its latest, or its next.
    public var game = ""
    /// When the game is, before it is played.
    public var date: Date?
    public var state = Game.State.pre
    /// How it ended or stands: "Final/OT", "MIL wins 4-1", "Tied 1-1".
    public var detail = ""
    /// The standings give this tie for now: it is not settled.
    public var projected = false

    public init(id: String = "", top: PlayoffTeam? = nil, bottom: PlayoffTeam? = nil, bye: Bool = false, game: String = "",
                date: Date? = nil, state: Game.State = .pre, detail: String = "", projected: Bool = false) {
        self.id = id
        self.top = top
        self.bottom = bottom
        self.bye = bye
        self.game = game
        self.date = date
        self.state = state
        self.detail = detail
        self.projected = projected
    }

    /// The team that goes through: the one that won, or the one that rests.
    public var winner: PlayoffTeam? {
        if bye { return top }
        return top?.won == true ? top : bottom?.won == true ? bottom : nil
    }
}

public extension PlayoffSlot {
    /// The series between two teams as a slot, `a` on top, from the playoff games of `a` seen from it.
    /// `need`: the wins that take the series. `started`: a game of these playoffs is known; until then
    /// the tie is what the standings give.
    static func series(_ a: PlayoffTeam?, _ b: PlayoffTeam?, games: [ClubGame], need: Int, id: String, started: Bool) -> PlayoffSlot {
        guard var a, var b else { return PlayoffSlot(id: id, top: a, bottom: b, projected: !started) }
        let played = games.filter { $0.opp.id == b.id }
        guard !played.isEmpty else { return PlayoffSlot(id: id, top: a, bottom: b, projected: !started) }
        // A game with no winner was not played.
        let done = played.filter { $0.state == "post" && $0.us != $0.them }
        let (won, lost) = (done.count { $0.won == true }, done.count { $0.won != true })
        (a.figure, b.figure) = ("\(won)", "\(lost)")
        (a.won, a.lost, b.won, b.lost) = (won >= need, lost >= need, lost >= need, won >= need)
        let detail: String
        if won >= need { detail = "\(a.abbr) wins \(won)-\(lost)" }
        else if lost >= need { detail = "\(b.abbr) wins \(lost)-\(won)" }
        else if won == lost { detail = won == 0 ? "" : "Tied \(won)-\(lost)" }
        else { detail = won > lost ? "\(a.abbr) leads \(won)-\(lost)" : "\(b.abbr) leads \(lost)-\(won)" }
        // The game to open: the next one to play, or the last one played. A series is live while one of
        // its games is played, and over once a team has its wins.
        let next = played.first { $0.state != "post" }
        let live = played.contains { $0.state == "in" }
        return PlayoffSlot(id: id, top: a, bottom: b, game: (next ?? played.last)?.id ?? "", date: next?.date,
                           state: live ? .live : (won >= need || lost >= need) ? .post : .pre, detail: detail)
    }
}

public struct PlayoffRound: Identifiable, Hashable, Sendable {
    public var title = ""
    /// Half as many as the round before, the first half of them of the first conference or league.
    /// The winner of a slot goes to the slot of half its place in the next round.
    public var slots: [PlayoffSlot] = []
    public var id: String { title }

    public init(title: String = "", slots: [PlayoffSlot] = []) {
        self.title = title
        self.slots = slots
    }
}

/// The playoffs of a season as a tree, from the first round to the final.
public struct PlayoffTree: Hashable, Sendable {
    public var rounds: [PlayoffRound] = []
    public var champion: PlayoffTeam?
    /// No game of these playoffs is known yet: the tree is what the standings give today.
    public var projected = false

    public init(rounds: [PlayoffRound] = [], champion: PlayoffTeam? = nil, projected: Bool = false) {
        self.rounds = rounds
        self.champion = champion
        self.projected = projected
    }

    public var isEmpty: Bool { rounds.allSatisfy { $0.slots.allSatisfy { $0.top == nil && $0.bottom == nil } } }
}
