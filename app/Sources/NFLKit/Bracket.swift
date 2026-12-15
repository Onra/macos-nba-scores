import Foundation
import LeagueKit
import NBAKit

/// The NFL's playoffs as a tree: in each conference the wild card round, where the best team rests, the
/// divisional round, the championship, then the Super Bowl between the two.
public enum NFLBracket {
    /// `rounds`: the games of the playoffs, round by round. `standings`: those of the season, for the
    /// seeds and the conferences. Until a game of the playoffs has its teams, the first round is what
    /// the standings give today.
    public static func tree(rounds: [NFLRound], standings: NFLStandings) -> PlayoffTree {
        func games(_ word: String) -> [NFLGame] {
            (rounds.first { $0.label.contains(word) }?.games ?? []).filter { $0.game.away.team.abbr != "TBD" && $0.game.home.team.abbr != "TBD" }
        }
        var wildCard: [PlayoffSlot] = [], divisional: [PlayoffSlot] = [], championship: [PlayoffSlot] = []
        var champions: [PlayoffTeam?] = []
        let started = !games("Wild").isEmpty
        for conference in standings.conferences {
            let seeds = conference.seeds
            let ids = Set(seeds.map(\.team.id))
            func seed(_ id: String) -> Int { seeds.first { $0.team.id == id }?.seed ?? 0 }
            func team(_ side: Side, against other: Side, state: Game.State) -> PlayoffTeam {
                let played = state != .pre
                let won = state == .post && (side.score ?? 0) > (other.score ?? 0)
                return PlayoffTeam(id: side.team.id, abbr: side.team.abbr, logo: side.team.logo, seed: seed(side.team.id),
                                   figure: played ? side.score.map(String.init) ?? "" : "", won: won,
                                   lost: state == .post && !won)
            }
            func slot(_ game: NFLGame) -> PlayoffSlot {
                // The team that hosts stands on top: it is the better seed, but in the Super Bowl.
                let g = game.game
                // Before a game ESPN's line is its hour on the East Coast: the date says it better.
                return PlayoffSlot(id: g.id, top: team(g.home, against: g.away, state: g.state), bottom: team(g.away, against: g.home, state: g.state),
                                   game: g.id, date: g.timeValid ? g.date : nil, state: g.state, detail: g.state == .pre ? "" : g.detail)
            }
            func standing(_ line: NFLStanding) -> PlayoffTeam {
                PlayoffTeam(id: line.team.id, abbr: line.team.abbr, logo: line.team.logo, seed: line.seed)
            }
            func mine(_ list: [NFLGame]) -> [NFLGame] { list.filter { ids.contains($0.game.home.team.id) && ids.contains($0.game.away.team.id) } }
            let name = conference.name

            // The first round: the games played, or those the standings give; the teams that rest.
            var first: [PlayoffSlot] = mine(games("Wild")).map(slot)
            let projected = first.isEmpty
            if projected, seeds.count >= NFLConference.playoffSpots {
                first = [(3, 4), (2, 5), (1, 6)].map { high, low in
                    PlayoffSlot(id: "\(name)-wc-\(high)", top: standing(seeds[high]), bottom: standing(seeds[low]), projected: !started)
                }
            }
            first.sort { ($0.top?.seed ?? 0) > ($1.top?.seed ?? 0) }
            let playing = Set(first.flatMap { [$0.top?.id, $0.bottom?.id].compactMap { $0 } })
            // Six teams a conference went to the playoffs until 2019, and two of them rested.
            let resting = seeds.prefix(first.count >= 3 ? 1 : 2).filter { !playing.contains($0.team.id) }
            var byes = resting.map { PlayoffSlot(id: "\(name)-bye-\($0.seed)", top: standing($0), bye: true, projected: !started) }

            // The second round, the game of the best seed first. Who meets whom there is settled after the
            // first round (the best seed left hosts the worst), so the first round is laid out to match.
            var second = mine(games("Divisional")).map(slot)
            second.sort { min($0.top?.seed ?? 9, $0.bottom?.seed ?? 9) < min($1.top?.seed ?? 9, $1.bottom?.seed ?? 9) }
            var ordered: [PlayoffSlot] = []
            for game in second {
                for id in [game.top?.id, game.bottom?.id].compactMap({ $0 }) {
                    if let index = byes.firstIndex(where: { $0.top?.id == id }) {
                        ordered.append(byes.remove(at: index))
                    } else if let index = first.firstIndex(where: { $0.top?.id == id || $0.bottom?.id == id }) {
                        ordered.append(first.remove(at: index))
                    }
                }
            }
            // What is not placed yet: a team that rests, then a game, and so on.
            while !byes.isEmpty || !first.isEmpty {
                if !byes.isEmpty { ordered.append(byes.removeFirst()) }
                if !first.isEmpty { ordered.append(first.removeFirst()) }
                if byes.isEmpty, !first.isEmpty { ordered.append(first.removeFirst()) }
            }
            while ordered.count < 4 { ordered.append(PlayoffSlot(id: "\(name)-wc-empty-\(ordered.count)")) }
            wildCard += ordered.prefix(4)

            // A team that rests is known to host the next round.
            for index in 0..<2 {
                if index < second.count {
                    divisional.append(second[index])
                } else {
                    let host = ordered[index * 2].bye ? ordered[index * 2].top : nil
                    divisional.append(PlayoffSlot(id: "\(name)-div-\(index)", top: host, projected: !started))
                }
            }
            let final = mine(games("Conference")).first.map(slot) ?? PlayoffSlot(id: "\(name)-championship")
            championship.append(final)
            champions.append(final.winner)
        }

        // The Super Bowl has no host: the first conference's champion stands on top.
        var superBowl = PlayoffSlot(id: "super-bowl", top: champions.first ?? nil, bottom: champions.count > 1 ? champions[1] : nil)
        if let game = games("Super").first {
            let g = game.game
            let firstIDs = Set(standings.conferences.first?.seeds.map(\.team.id) ?? [])
            let (a, b) = firstIDs.contains(g.home.team.id) ? (g.home, g.away) : (g.away, g.home)
            func team(_ side: Side, _ other: Side) -> PlayoffTeam {
                let won = g.state == .post && (side.score ?? 0) > (other.score ?? 0)
                return PlayoffTeam(id: side.team.id, abbr: side.team.abbr, logo: side.team.logo, seed: standings.line(team: side.team.id)?.seed ?? 0,
                                   figure: g.state != .pre ? side.score.map(String.init) ?? "" : "", won: won, lost: g.state == .post && !won)
            }
            superBowl = PlayoffSlot(id: g.id, top: team(a, b), bottom: team(b, a), game: g.id, date: g.timeValid ? g.date : nil, state: g.state,
                                    detail: g.state == .pre ? "" : g.detail)
        }
        // A champion's figure is its score in its last game: not what stands beside its name.
        for index in [0, 1] where superBowl.game.isEmpty {
            if index == 0 { superBowl.top?.figure = ""; superBowl.top?.won = false; superBowl.top?.lost = false }
            else { superBowl.bottom?.figure = ""; superBowl.bottom?.won = false; superBowl.bottom?.lost = false }
        }
        var champion = superBowl.winner
        champion?.figure = ""
        return PlayoffTree(rounds: [PlayoffRound(title: "Wild Card", slots: wildCard), PlayoffRound(title: "Divisional", slots: divisional),
                                    PlayoffRound(title: "Conference", slots: championship), PlayoffRound(title: "Super Bowl", slots: [superBowl])],
                           champion: champion, projected: !started)
    }
}
