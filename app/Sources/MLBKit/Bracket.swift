import Foundation
import LeagueKit
import NBAKit

/// Baseball's playoffs as a tree: in each league the wild card series, which the two best division
/// winners skip, the division series, the championship series, then the World Series between the two.
/// Nobody is seeded again on the way: 1 meets the winner of 4 and 5, 2 the winner of 3 and 6.
public enum MLBBracket {
    /// The first season of today's playoffs of twelve teams.
    public static let firstSeason = 2022

    /// How many wins take each round: best of three, of five, of seven and of seven.
    static let wins = [2, 3, 4, 4]

    /// The teams whose playoff games are to be had: the six seeds of each league.
    public static func teams(_ standings: MLBStandings) -> [String] {
        standings.leagues.flatMap { seeds($0).map(\.team.id) }
    }

    /// A league's six seeds: its division winners by record, then its three wild cards.
    static func seeds(_ league: MLBLeague) -> [MLBStanding] {
        league.leaders + league.wildCard.prefix(MLBLeague.wildCards).map(\.standing)
    }

    /// `games`: the playoff games of each seeded team, seen from it, in order, by ESPN's id of the team.
    /// With none played or scheduled, the tree is what the standings give today.
    public static func tree(standings: MLBStandings, games: [String: [ClubGame]]) -> PlayoffTree {
        let started = games.values.contains { !$0.isEmpty }
        var first: [PlayoffSlot] = [], second: [PlayoffSlot] = [], third: [PlayoffSlot] = []
        var pennants: [PlayoffTeam?] = []
        var seedOf: [String: MLBStanding] = [:]
        for league in standings.leagues {
            for (index, line) in seeds(league).enumerated() {
                var seeded = line
                seeded.seed = index + 1
                seedOf[line.team.id] = seeded
            }
        }
        func team(_ id: String) -> PlayoffTeam? {
            seedOf[id].map { PlayoffTeam(id: $0.team.id, abbr: $0.team.abbr, logo: $0.team.logo, seed: $0.seed) }
        }
        /// The series between two teams, as a slot: `a` on top. `round`: 0 for the wild card series.
        func series(_ a: PlayoffTeam?, _ b: PlayoffTeam?, round: Int, id: String) -> PlayoffSlot {
            guard var a, var b else { return PlayoffSlot(id: id, top: a, bottom: b, projected: !started) }
            let played = (games[a.id] ?? []).filter { $0.opp.id == b.id }
            let done = played.filter { $0.state == "post" && $0.us != $0.them }
            let (won, lost) = (done.count { $0.won == true }, done.count { $0.won != true })
            guard !played.isEmpty else { return PlayoffSlot(id: id, top: a, bottom: b, projected: !started) }
            (a.figure, b.figure) = ("\(won)", "\(lost)")
            let need = wins[round]
            (a.won, a.lost, b.won, b.lost) = (won >= need, lost >= need, lost >= need, won >= need)
            let detail: String
            if won >= need { detail = "\(a.abbr) wins \(won)-\(lost)" }
            else if lost >= need { detail = "\(b.abbr) wins \(lost)-\(won)" }
            else if won == lost { detail = won == 0 ? "" : "Tied \(won)-\(lost)" }
            else { detail = won > lost ? "\(a.abbr) leads \(won)-\(lost)" : "\(b.abbr) leads \(lost)-\(won)" }
            // The game to open: the next one to play, or the last one played.
            let next = played.first { $0.state != "post" }
            // A series is live while one of its games is played, and over once a team has its wins.
            let live = played.contains { $0.state == "in" }
            return PlayoffSlot(id: id, top: a, bottom: b, game: (next ?? played.last)?.id ?? "", date: next?.date,
                               state: live ? .live : (won >= need || lost >= need) ? .post : .pre, detail: detail)
        }
        for league in standings.leagues {
            let seeds = seeds(league).compactMap { team($0.team.id) }
            guard seeds.count == MLBLeague.playoffSpots else { continue }
            let name = league.name
            let low = series(seeds[3], seeds[4], round: 0, id: "\(name)-wc-45")
            let high = series(seeds[2], seeds[5], round: 0, id: "\(name)-wc-36")
            first += [PlayoffSlot(id: "\(name)-bye-1", top: seeds[0], bye: true, projected: !started), low,
                      PlayoffSlot(id: "\(name)-bye-2", top: seeds[1], bye: true, projected: !started), high]
            func through(_ slot: PlayoffSlot) -> PlayoffTeam? { slot.winner.flatMap { team($0.id) } }
            let upper = series(seeds[0], through(low), round: 1, id: "\(name)-ds-1")
            let lower = series(seeds[1], through(high), round: 1, id: "\(name)-ds-2")
            second += [upper, lower]
            let pennant = series(through(upper), through(lower), round: 2, id: "\(name)-cs")
            third.append(pennant)
            pennants.append(through(pennant))
        }
        guard pennants.count == 2 else { return PlayoffTree() }
        let final = series(pennants[0], pennants[1], round: 3, id: "world-series")
        return PlayoffTree(rounds: [PlayoffRound(title: "Wild Card", slots: first), PlayoffRound(title: "Division", slots: second),
                                    PlayoffRound(title: "League", slots: third), PlayoffRound(title: "World Series", slots: [final])],
                           champion: final.winner.flatMap { team($0.id) }, projected: !started)
    }
}
