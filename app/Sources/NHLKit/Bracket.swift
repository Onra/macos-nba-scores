import Foundation
import LeagueKit
import NBAKit

/// The Stanley Cup playoffs as a tree. Each conference sends the first three teams of its two divisions
/// and two wild cards; each division plays among its own for two rounds, the better of the two winners
/// taking the second wild card and the other the first; then the conference final, then the final. Every
/// series is the best of seven.
public enum NHLBracket {
    static let need = 4

    /// The teams whose playoff games are to be had: the eight of each conference.
    public static func teams(_ standings: NHLStandings) -> [String] {
        standings.conferences.flatMap { conference in
            conference.divisions.flatMap { $0.top.map(\.team.id) } + conference.wildCard.prefix(NHLConference.wildCards).map(\.team.id)
        }
    }

    /// `games`: the playoff games of each of those teams, seen from it, in order, by ESPN's id of the
    /// team. With none played or scheduled, the tree is what the standings give today.
    public static func tree(standings: NHLStandings, games: [String: [ClubGame]]) -> PlayoffTree {
        let started = games.values.contains { !$0.isEmpty }
        var known: [String: NHLStanding] = [:]
        for conference in standings.conferences {
            for division in conference.divisions {
                for line in division.teams { known[line.team.id] = line }
            }
        }
        func team(_ id: String) -> PlayoffTeam? {
            known[id].map { PlayoffTeam(id: $0.team.id, abbr: $0.team.abbr, logo: $0.team.logo, seed: $0.seed) }
        }
        func series(_ a: PlayoffTeam?, _ b: PlayoffTeam?, id: String) -> PlayoffSlot {
            PlayoffSlot.series(a, b, games: a.flatMap { games[$0.id] } ?? [], need: need, id: id, started: started)
        }
        func through(_ slot: PlayoffSlot) -> PlayoffTeam? { slot.winner.flatMap { team($0.id) } }

        var first: [PlayoffSlot] = [], second: [PlayoffSlot] = [], third: [PlayoffSlot] = []
        var champions: [PlayoffTeam?] = []
        for conference in standings.conferences {
            let divisions = conference.seeded
            let wild = conference.wildCard.prefix(NHLConference.wildCards).map(\.team.id)
            guard divisions.count == 2, divisions.allSatisfy({ $0.top.count == NHLConference.perDivision }), wild.count == NHLConference.wildCards else { continue }
            var halves: [PlayoffSlot] = []
            for (index, division) in divisions.enumerated() {
                let top = division.top.map(\.team.id)
                // The division's winner met the wild card it played first, whatever the standings say now.
                let guest = games[top[0]]?.first?.opp.id ?? wild[1 - index]
                let upper = series(team(top[0]), team(guest), id: "\(conference.name)-\(division.name)-1")
                let lower = series(team(top[1]), team(top[2]), id: "\(conference.name)-\(division.name)-2")
                first += [upper, lower]
                let next = series(through(upper), through(lower), id: "\(conference.name)-\(division.name)-final")
                second.append(next)
                halves.append(next)
            }
            let final = series(through(halves[0]), through(halves[1]), id: "\(conference.name)-final")
            third.append(final)
            champions.append(through(final))
        }
        guard champions.count == 2 else { return PlayoffTree() }
        let final = series(champions[0], champions[1], id: "stanley-cup")
        return PlayoffTree(rounds: [PlayoffRound(title: "First Round", slots: first), PlayoffRound(title: "Second Round", slots: second),
                                    PlayoffRound(title: "Conf. Finals", slots: third), PlayoffRound(title: "Stanley Cup", slots: [final])],
                           champion: through(final), projected: !started)
    }
}
