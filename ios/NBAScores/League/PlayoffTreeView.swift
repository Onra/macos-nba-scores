import LeagueKit
import NBAKit
import SwiftUI

/// The playoffs of a league as the tree of rounds, one round a page: the same tree as the NBA's.
struct PlayoffTreeView: View {
    let tree: PlayoffTree
    /// The names of the two halves of the tree, the first one on top: "AFC", "NFC".
    let halves: [String]
    @Environment(LeagueStore.self) private var store

    var body: some View {
        BracketView(rounds: tree.rounds.map { round in
            BracketRound(title: round.title, nodes: round.slots.map(node))
        }, champion: tree.champion.map { BracketChampion(name: name($0), logo: $0.logo ?? store.teams[$0.id]?.logo) }, halves: halves)
    }

    /// "Patriots", where there is room for more than "NE".
    private func name(_ team: PlayoffTeam) -> String {
        store.teams[team.id]?.shortName ?? team.abbr
    }

    private func line(_ team: PlayoffTeam?, projected: Bool) -> BracketLine {
        guard let team else { return BracketLine(projected: projected) }
        return BracketLine(seed: team.seed, name: name(team), logo: team.logo ?? store.teams[team.id]?.logo, figure: team.figure,
                           bold: team.won, dimmed: team.lost, projected: projected)
    }

    private func node(_ slot: PlayoffSlot) -> BracketNode {
        var node = BracketNode(id: slot.id, top: line(slot.top, projected: slot.projected))
        if slot.bye {
            // The team rests: nobody stands under it.
            node.bottom = BracketLine(name: "Bye", dimmed: true, projected: slot.projected)
            node.footer = "Skips this round"
        } else {
            node.bottom = line(slot.bottom, projected: slot.projected)
            // How it stands, and when it goes on: "TB leads 2-1 · Sat 24 Oct".
            let when = slot.state == .post ? nil : slot.date.map { "\(NFLDates.brief.string(from: $0)) · \($0.formatted(date: .omitted, time: .shortened))" }
            node.footer = [slot.detail, when ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
        }
        node.live = slot.state == .live
        node.route = slot.game.isEmpty ? nil : store.route(game: slot.game)
        return node
    }
}
