import LeagueKit
import NBAKit
import SwiftUI

/// A team in a tie of a bracket.
struct TVBracketLine: Hashable {
    var seed = 0
    var name = ""
    var logo: URL?
    /// Its score, or its wins in the series.
    var figure = ""
    var bold = false
    var dimmed = false
}

/// A tie of a bracket: two teams, how it stands, and the game or the series it opens.
struct TVBracketNode: Identifiable {
    var id: String
    var top = TVBracketLine()
    var bottom = TVBracketLine()
    var footer = ""
    var live = false
    /// Not played yet, and drawn from the standings as they are.
    var projected = false
    var route: Route?
}

struct TVBracketRound: Identifiable {
    var title: String
    var nodes: [TVBracketNode]
    var id: String { title }
}

/// A bracket over the width of the screen: a column a round, from the first one to the final, each
/// tie a card that opens its game. The rounds past the edge are a press of the remote away.
struct TVBracket: View {
    let rounds: [TVBracketRound]
    var champion: (name: String, logo: URL?)?

    var body: some View {
        ScrollView(.horizontal) {
            HStack(alignment: .center, spacing: 50) {
                ForEach(rounds) { round in
                    VStack(spacing: 26) {
                        Text(round.title).font(.headline).foregroundStyle(.secondary)
                        ForEach(round.nodes) { node in
                            if let route = node.route {
                                NavigationLink(value: route) { card(node) }.buttonStyle(.card)
                            } else {
                                card(node).modifier(TVPane()).focusable()
                            }
                        }
                    }
                }
                if let champion {
                    VStack(spacing: 16) {
                        Image(systemName: "trophy.fill").font(.title2).foregroundStyle(.yellow)
                        Logo(url: champion.logo, size: 150)
                        Text(champion.name).font(.headline)
                        Text("Champion").font(.caption).foregroundStyle(.secondary)
                    }
                    .padding(30)
                }
            }
            .padding(.horizontal, TVLayout.side)
            .padding(.vertical, 30)
        }
        .scrollClipDisabled()
        .focusSection()
    }

    private func card(_ node: TVBracketNode) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            line(node.top)
            line(node.bottom)
            if !node.footer.isEmpty || node.live {
                HStack(spacing: 8) {
                    if node.live { Circle().fill(.red).frame(width: 10, height: 10) }
                    Text(node.footer).font(.caption).foregroundStyle(node.live ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary)).lineLimit(1)
                }
            }
        }
        .padding(20)
        .frame(width: 400, alignment: .leading)
        .opacity(node.projected ? 0.6 : 1)
    }

    private func line(_ line: TVBracketLine) -> some View {
        HStack(spacing: 12) {
            Text(line.seed > 0 ? "\(line.seed)" : "").font(.caption).monospacedDigit().foregroundStyle(.secondary).frame(width: 30, alignment: .trailing)
            Logo(url: line.logo, size: 40)
            Text(line.name.isEmpty ? "TBD" : line.name).font(.callout.weight(line.bold ? .bold : .regular)).lineLimit(1)
            Spacer(minLength: 6)
            Text(line.figure).font(.callout.weight(line.bold ? .bold : .regular)).monospacedDigit()
        }
        .opacity(line.dimmed ? 0.5 : 1)
    }
}

extension TVBracket {
    /// The playoffs of a league as its tree of rounds.
    init(tree: PlayoffTree, store: LeagueStore) {
        func name(_ team: PlayoffTeam) -> String { store.teams[team.id]?.shortName ?? team.abbr }
        func line(_ team: PlayoffTeam?) -> TVBracketLine {
            guard let team else { return TVBracketLine() }
            return TVBracketLine(seed: team.seed, name: name(team), logo: team.logo ?? store.teams[team.id]?.logo, figure: team.figure,
                                 bold: team.won, dimmed: team.lost)
        }
        rounds = tree.rounds.map { round in
            TVBracketRound(title: round.title, nodes: round.slots.map { slot in
                var node = TVBracketNode(id: slot.id, top: line(slot.top), projected: slot.projected)
                if slot.bye {
                    node.bottom = TVBracketLine(name: "Bye", dimmed: true)
                    node.footer = "Skips this round"
                } else {
                    node.bottom = line(slot.bottom)
                    let when = slot.state == .post ? nil : slot.date.map { $0.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute()) }
                    node.footer = [slot.detail, when ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
                }
                node.live = slot.state == .live
                node.route = slot.game.isEmpty ? nil : store.route(game: slot.game)
                return node
            })
        }
        champion = tree.champion.map { (name($0), $0.logo ?? store.teams[$0.id]?.logo) }
    }
}
