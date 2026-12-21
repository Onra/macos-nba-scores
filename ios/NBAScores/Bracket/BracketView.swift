import NBAKit
import SwiftUI

/// One team of a card of the tree.
struct BracketLine: Hashable {
    var seed = 0
    var name = "TBD"
    var logo: URL?
    /// Its wins in the series, or its score in the game.
    var figure = ""
    var bold = false
    var dimmed = false
    /// A place the tables give for now.
    var projected = false
}

/// A series or a game of the tree.
struct BracketNode: Identifiable, Hashable {
    let id: String
    var top = BracketLine()
    var bottom = BracketLine()
    /// Under the teams: when it is played, or how it stands.
    var footer = ""
    var live = false
    var route: Route?
}

struct BracketRound: Identifiable, Hashable {
    let title: String
    /// Half as many as the round before, the first half of them of the first conference.
    var nodes: [BracketNode]
    var id: String { title }
}

struct BracketChampion: Hashable {
    var name: String
    var logo: URL?
}

/// A knockout tree, one round a page: the round on screen is packed, the next one shows at its side, each
/// of its cards between the two it comes from. Swiping to the next round packs it in turn, and so on to
/// the final and the champion.
struct BracketView: View {
    let rounds: [BracketRound]
    var champion: BracketChampion?
    /// The names of the two halves of the tree, the first one on top.
    var halves: [String] = ["West", "East"]

    @State private var width: CGFloat = 390
    @State private var offset: CGFloat = 0
    @State private var position = ScrollPosition()

    private let cardHeight: CGFloat = 72
    /// From a card to the next in the round on screen.
    private let pitch: CGFloat = 82
    /// The room of a half's name, above it.
    private let labelHeight: CGFloat = 24

    private var column: CGFloat { (width * 0.62).rounded() }
    private var cardWidth: CGFloat { column - 22 }
    private var last: Int { max(rounds.count - 1, 0) }
    /// The round on screen, and how far towards the next one.
    private var progress: CGFloat { min(max(offset / max(column, 1), 0), CGFloat(last)) }

    var body: some View {
        let progress = progress
        VStack(spacing: 12) {
            tabs(selected: Int(progress.rounded()))
            ScrollView(.horizontal) {
                ZStack(alignment: .topLeading) {
                    ForEach(rounds.indices, id: \.self) { r in
                        if r < last {
                            BracketLinks(links: links(from: r, progress)).stroke(.separator, lineWidth: 1.5)
                                .opacity(opacity(r, progress))
                        }
                        ForEach(Array(rounds[r].nodes.enumerated()), id: \.element.id) { i, node in
                            BracketCard(node: node, final: r == last)
                                .frame(width: cardWidth, height: cardHeight)
                                .position(x: x(r) + cardWidth / 2, y: y(r, i, progress))
                                .opacity(opacity(r, progress))
                        }
                    }
                    labels(progress)
                    crown(progress)
                }
                .frame(width: CGFloat(last) * column + width, height: height(progress), alignment: .topLeading)
            }
            .scrollIndicators(.hidden)
            .scrollTargetBehavior(ColumnSnap(column: column, last: last))
            .scrollPosition($position)
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.x } action: { _, x in offset = x }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .sensoryFeedback(.selection, trigger: Int(progress.rounded()))
    }

    // MARK: Where things are

    private func x(_ round: Int) -> CGFloat { Theme.margin + CGFloat(round) * column }

    /// From a card to the next in a round: the pitch for the round on screen, twice that for the next one,
    /// half of it for the one that has just left.
    private func spacing(_ round: Int, _ progress: CGFloat) -> CGFloat {
        pitch * pow(2, CGFloat(round) - progress)
    }

    /// The gap between the two halves, where the second one is named.
    private var halfGap: CGFloat { rounds.first.map { $0.nodes.count > 1 } == true ? labelHeight : 0 }

    private func y(_ round: Int, _ index: Int, _ progress: CGFloat) -> CGFloat {
        let count = rounds[round].nodes.count
        let base = labelHeight + (CGFloat(index) + 0.5) * spacing(round, progress)
        // The final sits between the halves; the cards of the second half come after the gap.
        if count == 1 { return base + halfGap / 2 }
        return base + (index >= count / 2 ? halfGap : 0)
    }

    private func height(_ progress: CGFloat) -> CGFloat {
        let first = CGFloat(rounds.first?.nodes.count ?? 1)
        return labelHeight + halfGap + first * pitch * pow(2, -progress) + 8
    }

    /// A round fades as it leaves by the left.
    private func opacity(_ round: Int, _ progress: CGFloat) -> CGFloat {
        min(max(1 - (progress - CGFloat(round)) * 1.4, 0), 1)
    }

    private func links(from round: Int, _ progress: CGFloat) -> [BracketLinks.Link] {
        rounds[round].nodes.indices.map { i in
            BracketLinks.Link(from: CGPoint(x: x(round) + cardWidth, y: y(round, i, progress)),
                              to: CGPoint(x: x(round + 1), y: y(round + 1, i / 2, progress)))
        }
    }

    // MARK: Around the cards

    /// The rounds, by name: the one on screen is marked, and a tap goes to another.
    private func tabs(selected: Int) -> some View {
        HStack(spacing: 6) {
            ForEach(rounds.indices, id: \.self) { r in
                Button {
                    withAnimation(.snappy) { position.scrollTo(x: CGFloat(r) * column) }
                } label: {
                    Text(rounds[r].title)
                        .font(.footnote.weight(r == selected ? .semibold : .regular))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .padding(.vertical, 7)
                        .frame(maxWidth: .infinity)
                        .background(r == selected ? AnyShapeStyle(.tint.opacity(0.16)) : AnyShapeStyle(Theme.card), in: .capsule)
                        .foregroundStyle(r == selected ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, Theme.margin)
    }

    /// The names of the halves, which stay on the left of the screen and go with the final.
    @ViewBuilder private func labels(_ progress: CGFloat) -> some View {
        if halfGap > 0, halves.count == 2 {
            let first = CGFloat(rounds.first?.nodes.count ?? 2)
            let fade = min(max(CGFloat(last) - progress, 0), 1)
            Group {
                Caption(halves[0]).offset(x: offset + Theme.margin + 2, y: 4)
                Caption(halves[1]).offset(x: offset + Theme.margin + 2, y: labelHeight + first / 2 * pitch * pow(2, -progress) + 4)
            }
            .opacity(fade)
        }
    }

    /// The champion, beside the final.
    @ViewBuilder private func crown(_ progress: CGFloat) -> some View {
        let room = width - 2 * Theme.margin - column
        let at = CGPoint(x: x(last) + column + room / 2, y: y(last, 0, progress))
        VStack(spacing: 6) {
            Image(systemName: "trophy.fill")
                .font(.system(size: 26))
                .foregroundStyle(champion == nil ? AnyShapeStyle(.quaternary) : AnyShapeStyle(.yellow))
            if let champion {
                Logo(url: champion.logo, size: 36)
                Text(champion.name).font(.footnote.weight(.bold)).lineLimit(1).minimumScaleFactor(0.7)
            } else {
                Text("Champion").font(.caption).foregroundStyle(.tertiary)
            }
        }
        .frame(width: max(room, 60))
        .position(at)
    }
}

/// The scroll stops on a round.
private struct ColumnSnap: ScrollTargetBehavior {
    let column: CGFloat
    let last: Int

    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        guard column > 0 else { return }
        // One round at a time, however hard the swipe.
        let start = (context.originalTarget.rect.origin.x / column).rounded()
        let wanted = (target.rect.origin.x / column).rounded()
        let index = min(max(min(max(wanted, start - 1), start + 1), 0), CGFloat(last))
        target.rect.origin.x = index * column
    }
}

/// Elbow connectors between a card and the one its winner goes to.
private struct BracketLinks: Shape {
    struct Link {
        let from: CGPoint
        let to: CGPoint
    }

    let links: [Link]

    func path(in rect: CGRect) -> Path {
        var path = Path()
        for link in links {
            let middle = (link.from.x + link.to.x) / 2
            path.move(to: link.from)
            path.addLine(to: CGPoint(x: middle, y: link.from.y))
            path.addLine(to: CGPoint(x: middle, y: link.to.y))
            path.addLine(to: link.to)
        }
        return path
    }
}

/// A card of the tree: two teams, and a line under them.
private struct BracketCard: View {
    let node: BracketNode
    var final = false

    var body: some View {
        let card = VStack(spacing: 0) {
            line(node.top)
            line(node.bottom)
            if !node.footer.isEmpty {
                Text(node.footer)
                    .font(.caption2)
                    .monospacedDigit()
                    .foregroundStyle(node.live ? AnyShapeStyle(Theme.live) : AnyShapeStyle(.secondary))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 3)
            }
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.card, in: .rect(cornerRadius: 14))
        .overlay {
            if node.live || final {
                RoundedRectangle(cornerRadius: 14)
                    .strokeBorder(node.live ? AnyShapeStyle(Theme.live.opacity(0.8)) : AnyShapeStyle(.tint.opacity(0.7)), lineWidth: 1.5)
            }
        }
        .contentShape(.rect)
        if let route = node.route {
            PaneLink(value: route) { card }.buttonStyle(.plain)
        } else {
            card
        }
    }

    private func line(_ line: BracketLine) -> some View {
        HStack(spacing: 6) {
            if line.seed > 0 {
                Text("\(line.seed)").font(.caption2).monospacedDigit().foregroundStyle(.tertiary).lineLimit(1).minimumScaleFactor(0.7).frame(width: 12, alignment: .trailing)
            }
            Logo(url: line.logo, size: 20).opacity(line.dimmed ? 0.7 : 1)
            Text(line.name).lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 2)
            Text(line.figure)
        }
        .font(.subheadline.weight(line.bold ? .bold : .regular))
        .monospacedDigit()
        .foregroundStyle(line.name == "TBD" ? .tertiary : line.dimmed ? .secondary : .primary)
        .opacity(line.projected ? 0.6 : 1)
        .frame(height: 24)
    }
}

/// "Sat 23 May · Final", or the tip-off time for a game to come.
func gameWhen(day: String, date: String, state: Game.State, detail: String) -> String {
    let label = GameDay.label(day)
    guard state == .pre else { return detail.isEmpty ? label : "\(label) · \(detail)" }
    guard let tipoff = Game.tipoff(date) else { return label }
    return "\(label) · \(tipoff.formatted(date: .omitted, time: .shortened))"
}
