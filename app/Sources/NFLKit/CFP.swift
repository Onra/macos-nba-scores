import Foundation
import LeagueKit
import NBAKit

/// College football's playoff as a tree: twelve teams seeded by the committee, of which the first four
/// rest in the first round, then the quarterfinals, the semifinals and the national championship, which
/// are played in the bowls.
public enum CFPBracket {
    /// The first round as the seeds make it: who rests, and the game whose winner it then plays.
    static let quarters: [(rests: Int, plays: (Int, Int))] = [(1, (8, 9)), (4, (5, 12)), (2, (7, 10)), (3, (6, 11))]

    /// The games of the playoff among those of a postseason: ESPN notes each "College Football Playoff
    /// First Round Game", "… Quarterfinal at the Rose Bowl".
    public static func games(_ postseason: [NFLGame]) -> [NFLGame] {
        postseason.filter { $0.game.note.contains("College Football Playoff") }
    }

    /// `games`: those of the playoff. `seeds`: the committee's twelve, in order; without them the
    /// seeds are those the games give their teams.
    public static func tree(games: [NFLGame], seeds: [PollRank]) -> PlayoffTree {
        var seedOf: [String: Int] = [:], known: [Int: PlayoffTeam] = [:]
        for line in seeds where (1...12).contains(line.rank) {
            seedOf[line.team.id] = line.rank
            known[line.rank] = PlayoffTeam(id: line.team.id, abbr: line.team.abbr, logo: line.team.logo, seed: line.rank)
        }
        func round(_ word: String) -> [NFLGame] { games.filter { $0.game.note.contains(word) } }
        // The first round gives its teams their seeds when the committee's list is not had.
        for game in round("First Round") {
            for side in [game.game.home, game.game.away] where seedOf[side.team.id] == nil {
                guard let rank = side.rank, (5...12).contains(rank) else { continue }
                seedOf[side.team.id] = rank
                known[rank] = PlayoffTeam(id: side.team.id, abbr: side.team.abbr, logo: side.team.logo, seed: rank)
            }
        }
        for game in round("Quarterfinal") {
            for side in [game.game.home, game.game.away] where seedOf[side.team.id] == nil {
                guard let rank = side.rank, (1...4).contains(rank) else { continue }
                seedOf[side.team.id] = rank
                known[rank] = PlayoffTeam(id: side.team.id, abbr: side.team.abbr, logo: side.team.logo, seed: rank)
            }
        }
        func team(_ side: Side, against other: Side, state: Game.State) -> PlayoffTeam? {
            guard !side.team.id.isEmpty, side.team.abbr != "TBD", side.team.id != "-1", side.team.id != "-2" else { return nil }
            let won = state == .post && (side.score ?? 0) > (other.score ?? 0)
            return PlayoffTeam(id: side.team.id, abbr: side.team.abbr, logo: side.team.logo, seed: seedOf[side.team.id] ?? side.rank ?? 0,
                               figure: state != .pre ? side.score.map(String.init) ?? "" : "", won: won, lost: state == .post && !won)
        }
        /// A game as a slot. `first`: the ids of the teams that stand on top, when one of them plays.
        func slot(_ game: NFLGame, first: Set<String> = []) -> PlayoffSlot {
            let g = game.game
            let (a, b) = (team(g.home, against: g.away, state: g.state), team(g.away, against: g.home, state: g.state))
            // The better seed on top, unless the tree says who comes from above.
            var top = a, bottom = b
            if let a, let b {
                let swap = first.isEmpty ? (b.seed > 0 && (a.seed == 0 || b.seed < a.seed)) : (first.contains(b.id) && !first.contains(a.id))
                if swap { (top, bottom) = (b, a) }
            } else if a == nil {
                (top, bottom) = (b, nil)
            }
            return PlayoffSlot(id: g.id, top: top, bottom: bottom, game: g.id, date: g.timeValid ? g.date : nil, state: g.state,
                               detail: g.state == .pre ? "" : g.detail)
        }
        func plays(_ game: NFLGame, _ ids: Set<String>) -> Bool {
            ids.contains(game.game.home.team.id) || ids.contains(game.game.away.team.id)
        }
        func ids(_ slots: [PlayoffSlot]) -> Set<String> {
            Set(slots.flatMap { [$0.top?.id, $0.bottom?.id].compactMap { $0 } })
        }
        /// A team as it stands before its next game: no score beside it.
        func fresh(_ team: PlayoffTeam?) -> PlayoffTeam? {
            guard var team else { return nil }
            (team.figure, team.won, team.lost) = ("", false, false)
            return team
        }

        var first: [PlayoffSlot] = [], quarter: [PlayoffSlot] = []
        for (index, pair) in quarters.enumerated() {
            let rests = known[pair.rests]
            let playing = Set([known[pair.plays.0]?.id, known[pair.plays.1]?.id].compactMap { $0 })
            let opener = round("First Round").first { plays($0, playing) }.map { slot($0) }
                ?? PlayoffSlot(id: "cfp-first-\(index)", top: known[pair.plays.0], bottom: known[pair.plays.1])
            first.append(PlayoffSlot(id: "cfp-bye-\(index)", top: rests, bye: rests != nil))
            first.append(opener)
            let here = Set([rests?.id].compactMap { $0 }).union(ids([opener]))
            let resting = Set([rests?.id].compactMap { $0 })
            quarter.append(round("Quarterfinal").first { plays($0, here) }.map { slot($0, first: resting) }
                ?? PlayoffSlot(id: "cfp-quarter-\(index)", top: rests, bottom: fresh(opener.winner)))
        }
        var semis: [PlayoffSlot] = []
        var placed: Set<String> = []
        for index in 0..<2 {
            let above = [quarter[index * 2], quarter[index * 2 + 1]]
            let game = round("Semifinal").first { plays($0, ids(above)) && !placed.contains($0.id) }
            if let game { placed.insert(game.id) }
            semis.append(game.map { slot($0, first: ids([above[0]])) }
                ?? PlayoffSlot(id: "cfp-semi-\(index)", top: fresh(above[0].winner), bottom: fresh(above[1].winner)))
        }
        // A semifinal whose teams are not known yet still has its day and its bowl.
        let open = round("Semifinal").filter { !placed.contains($0.id) }
        for (index, game) in zip(semis.indices.filter { semis[$0].game.isEmpty }, open) {
            semis[index].game = game.id
            semis[index].date = game.game.timeValid ? game.game.date : nil
        }
        var final = PlayoffSlot(id: "cfp-final", top: fresh(semis[0].winner), bottom: fresh(semis[1].winner))
        if let game = round("National Championship").first {
            let played = slot(game, first: ids([semis[0]]))
            if played.top != nil || played.bottom != nil { final = played } else {
                final.game = game.id
                final.date = game.game.timeValid ? game.game.date : nil
            }
        }
        return PlayoffTree(rounds: [PlayoffRound(title: "First Round", slots: first), PlayoffRound(title: "Quarterfinals", slots: quarter),
                                    PlayoffRound(title: "Semifinals", slots: semis), PlayoffRound(title: "Championship", slots: [final])],
                           champion: fresh(final.winner))
    }
}
