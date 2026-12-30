import LeagueKit
import NBAKit
import SoccerKit
import SwiftUI

/// Two players of a sport to set side by side, by ESPN's ids.
struct CompareKey: Hashable {
    let sport: Sport
    let a: String
    let b: String
}

/// One of the two players of a comparison: what the top of the page shows of him.
struct Contender {
    var id = ""
    var name = ""
    /// "Guard · #2"
    var tag = ""
    var team = ""
    var logo: URL?
    var headshot: URL?
    var colors = TeamColors.neutral
    var route: Route

    /// What names him above a column: his last name.
    var short: String { name.split(separator: " ").dropFirst().joined(separator: " ").isEmpty ? name : name.split(separator: " ").dropFirst().joined(separator: " ") }
}

/// Two players of the same sport side by side: who they are, then figure by figure who has the better
/// of it. On a wide page (an iPad) the sections stand in two columns under a larger top.
struct CompareView: View {
    let sport: Sport
    @State private var left: String
    @State private var right: String
    @State private var picking = false
    @State private var width: CGFloat = 0
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme

    init(key: CompareKey) {
        sport = key.sport
        _left = State(initialValue: key.a)
        _right = State(initialValue: key.b)
    }

    /// The width from which the page has room for two columns.
    static let wide: CGFloat = 700

    var body: some View {
        let a = contender(left), b = contender(right)
        ScrollView {
            if let a, let b, let comparison = comparison() {
                let tints = CompareView.tints(a.colors, b.colors, dark: scheme == .dark)
                Columns(minWidth: 340) {
                    CompareHeader(a: a, b: b, wide: width >= CompareView.wide).fullRow()
                    Tally(tally: comparison.tally, tints: tints).fullRow()
                    ForEach(comparison.sections) { section in
                        CompareSection(section: section, a: a, b: b, tints: tints)
                    }
                }
                .padding(.horizontal, Theme.margin)
                .padding(.bottom, 24)
            } else {
                LoadingView(failed: failed(left) || failed(right)) {
                    await load(left, force: true)
                    await load(right, force: true)
                }
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .background(Theme.page)
        .navigationTitle("Comparison")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { withAnimation(.snappy) { (left, right) = (right, left) } } label: { Image(systemName: "arrow.left.arrow.right") }
                    .accessibilityLabel("Swap sides")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button { picking = true } label: { Image(systemName: "person.crop.circle.badge.plus") }
                    .accessibilityLabel("Compare with another player")
            }
        }
        .sheet(isPresented: $picking) {
            ComparePicker(sport: sport, me: left, name: a?.name ?? "") { result in
                picking = false
                right = result.target
            }
            .sheetRoom()
        }
        .refreshable {
            await load(left, force: true)
            await load(right, force: true)
        }
        .task(id: [left, right]) {
            async let first: Void = load(left)
            await load(right)
            await first
        }
    }

    // MARK: The two players

    private func load(_ id: String, force: Bool = false) async {
        switch sport {
        case .nba:
            if force || model.players[id] == nil { await model.fetchPlayer(id, force: force) }
        case .ucl:
            await model.ucl.fetchCard(id, force: force)
            if let card = model.ucl.cards[id], card.headshot == nil {
                await model.ucl.fetchPortrait(id, name: card.name, club: card.team.name)
            }
        default:
            await model.store(for: sport)?.fetchPlayer(id, force: force)
        }
    }

    private func failed(_ id: String) -> Bool {
        switch sport {
        case .nba: model.failedPlayers.contains(id)
        case .ucl: model.ucl.failedCards.contains(id)
        default: model.store(for: sport)?.failedPlayers.contains(id) ?? true
        }
    }

    private func contender(_ id: String) -> Contender? {
        switch sport {
        case .nba:
            guard let card = model.players[id] else { return nil }
            return Contender(id: id, name: card.name, tag: [card.position, card.jersey].filter { !$0.isEmpty }.joined(separator: " · "),
                             team: card.retired || card.status == "Free Agent" ? card.teamText : model.teams[card.teamID]?.shortName ?? card.team,
                             logo: card.retired ? nil : model.teams[card.teamID]?.logo, headshot: card.headshot,
                             colors: model.colors(team: card.teamID), route: .player(id))
        case .ucl:
            let ucl = model.ucl
            guard let card = ucl.cards[id] else { return nil }
            return Contender(id: id, name: card.name, tag: [card.position, card.jersey.isEmpty ? "" : "#\(card.jersey)"].filter { !$0.isEmpty }.joined(separator: " · "),
                             team: card.team.shortName ?? card.team.name, logo: card.team.logo, headshot: card.headshot ?? ucl.portraits[id],
                             colors: TeamColors(card.team) ?? ucl.colors(team: card.team.id), route: .ucl(.player(id)))
        default:
            guard let store = model.store(for: sport), let card = store.players[id] else { return nil }
            return Contender(id: id, name: card.name, tag: [card.position, card.jersey.isEmpty ? "" : "#\(card.jersey)"].filter { !$0.isEmpty }.joined(separator: " · "),
                             team: store.teams[card.teamID]?.shortName ?? card.team, logo: store.teams[card.teamID]?.logo, headshot: card.headshot,
                             colors: store.colors(team: card.teamID), route: store.route(player: id))
        }
    }

    private func comparison() -> Comparison? {
        switch sport {
        case .nba:
            guard let a = model.players[left], let b = model.players[right] else { return nil }
            return Comparison(a, b)
        case .ucl:
            guard let a = model.ucl.cards[left], let b = model.ucl.cards[right] else { return nil }
            return Comparison(a, b, names: SoccerPlayerView.names, season: "Champions League \(SoccerModel.label(a.season))")
        default:
            guard let store = model.store(for: sport), let a = store.players[left], let b = store.players[right] else { return nil }
            return Comparison(a, b)
        }
    }

    /// A colour for each player's bars: his team's, and another one for the second player when the two
    /// would not be told apart (two teammates, two teams in red).
    static func tints(_ a: TeamColors, _ b: TeamColors, dark: Bool) -> (left: Color, right: Color) {
        let first = a.accentRGB(dark: dark)
        func far(_ rgb: RGB) -> Bool {
            abs(rgb.red - first.red) + abs(rgb.green - first.green) + abs(rgb.blue - first.blue) > 0.45
        }
        func readable(_ rgb: RGB) -> Bool { dark ? rgb.luminance > 0.09 : rgb.luminance < 0.6 }
        // His team's colour, its second one as it is or brought to where it is read, then a blue and an orange.
        var choices = [b.accentRGB(dark: dark)]
        if let other = b.alternate {
            choices += [other, other.mixed(with: dark ? RGB(red: 1, green: 1, blue: 1) : RGB(red: 0, green: 0, blue: 0), 0.35)]
        }
        choices += [RGB(red: 0.1, green: 0.5, blue: 0.95), RGB(red: 0.95, green: 0.55, blue: 0.1)]
        return (first.color, (choices.first { far($0) && readable($0) } ?? choices[0]).color)
    }
}

// MARK: The top of the page

/// The two players face to face, each on his team's colour: side by side with large portraits on a wide
/// page, each one under his portrait on a phone. A player opens his page.
private struct CompareHeader: View {
    let a: Contender
    let b: Contender
    let wide: Bool
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 0) {
            side(a, trailing: false)
            side(b, trailing: true)
        }
        .overlay {
            Text("VS")
                .font(.system(size: wide ? 15 : 12, weight: .heavy, design: .rounded))
                .foregroundStyle(.black.opacity(0.8))
                .frame(width: wide ? 44 : 34, height: wide ? 44 : 34)
                .background(.white, in: .circle)
                .shadow(color: .black.opacity(0.25), radius: 6, y: 2)
        }
        .clipShape(.rect(cornerRadius: 26))
        // A black band (the Spurs') on a dark page has no edge of its own.
        .overlay {
            if scheme == .dark { RoundedRectangle(cornerRadius: 26).strokeBorder(.white.opacity(0.16), lineWidth: 1) }
        }
    }

    private func side(_ player: Contender, trailing: Bool) -> some View {
        PaneLink(value: player.route) {
            Group {
                if wide {
                    HStack(spacing: 18) {
                        if trailing { words(player, alignment: .trailing) }
                        portrait(player, size: 112)
                        if !trailing { words(player, alignment: .leading) }
                    }
                    .frame(maxWidth: .infinity, alignment: trailing ? .trailing : .leading)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 22)
                } else {
                    VStack(spacing: 8) {
                        portrait(player, size: 76)
                        words(player, alignment: .center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 16)
                }
            }
            .foregroundStyle(.white)
            .frame(maxHeight: .infinity)
            .background {
                LinearGradient(colors: [player.colors.band.mix(with: .white, by: scheme == .dark ? 0.1 : 0), player.colors.band.mix(with: .black, by: 0.3)],
                               startPoint: trailing ? .topTrailing : .topLeading, endPoint: trailing ? .bottomLeading : .bottomTrailing)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    private func words(_ player: Contender, alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: wide ? 5 : 3) {
            Text(player.name)
                .font(wide ? .title2.weight(.bold) : .headline)
                .multilineTextAlignment(alignment == .center ? .center : alignment == .trailing ? .trailing : .leading)
                .lineLimit(2)
                .minimumScaleFactor(0.75)
            if !player.tag.isEmpty {
                Text(player.tag).font(wide ? .subheadline.weight(.medium) : .caption.weight(.medium)).opacity(0.85).lineLimit(1).minimumScaleFactor(0.8)
            }
            if !player.team.isEmpty {
                HStack(spacing: 5) {
                    if let logo = player.logo { Logo(url: logo, size: wide ? 20 : 16, dark: true) }
                    Text(player.team).font(wide ? .subheadline.weight(.semibold) : .caption.weight(.semibold)).lineLimit(1)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(.white.opacity(0.18), in: .capsule)
                .padding(.top, 2)
            }
        }
    }

    /// His portrait in a disc; until there is one, his initials.
    @ViewBuilder private func portrait(_ player: Contender, size: CGFloat) -> some View {
        Group {
            if let url = player.headshot {
                RemoteImage(url, fill: true)
            } else {
                Text(player.name.split(separator: " ").compactMap(\.first).prefix(2).map(String.init).joined())
                    .font(.system(size: size * 0.36, weight: .heavy, design: .rounded))
            }
        }
        .frame(width: size, height: size)
        .background(.white.opacity(0.16))
        .clipShape(.circle)
        .overlay { Circle().strokeBorder(.white.opacity(0.35), lineWidth: 2) }
    }
}

/// How many figures each player has the better of, over the whole page.
private struct Tally: View {
    let tally: (left: Int, right: Int)
    let tints: (left: Color, right: Color)

    var body: some View {
        if tally.left + tally.right > 0 {
            HStack(spacing: 14) {
                Text("\(tally.left)").font(.title.weight(.heavy)).monospacedDigit().foregroundStyle(tints.left)
                VStack(spacing: 7) {
                    Caption("Figures led")
                    DuelBar(share: Double(tally.left) / Double(tally.left + tally.right), lead: 0, tints: tints, height: 8, both: true)
                }
                Text("\(tally.right)").font(.title.weight(.heavy)).monospacedDigit().foregroundStyle(tints.right)
            }
            .card()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Figures led: \(tally.left) to \(tally.right)")
        }
    }
}

// MARK: A section

/// A section of the comparison: its title, the two names above their columns, then a row a figure.
private struct CompareSection: View {
    let section: Comparison.Section
    let a: Contender
    let b: Contender
    let tints: (left: Color, right: Color)

    var body: some View {
        VStack(spacing: 10) {
            SectionTitle(section.title)
            VStack(spacing: 0) {
                names
                Divider()
                Rows(section.rows) { row in
                    CompareRow(row: row, facts: section.facts, tints: tints)
                }
            }
            .modifier(InsetCard())
        }
    }

    /// Whose column is whose, with how many of the section's figures each has the better of.
    private var names: some View {
        let tally = section.tally
        return HStack(spacing: 6) {
            Circle().fill(tints.left).frame(width: 8, height: 8)
            Text(a.short).lineLimit(1)
            if !section.facts { Text("\(tally.left)").monospacedDigit().foregroundStyle(.secondary) }
            Spacer(minLength: 8)
            if !section.facts { Text("\(tally.right)").monospacedDigit().foregroundStyle(.secondary) }
            Text(b.short).lineLimit(1)
            Circle().fill(tints.right).frame(width: 8, height: 8)
        }
        .font(.caption.weight(.bold))
        .padding(.vertical, 10)
    }
}

/// A figure of the two players: the left one's, what it is, the right one's, the better one in bold;
/// under them, a bar split by the part each has of the two.
private struct CompareRow: View {
    let row: Comparison.Row
    let facts: Bool
    let tints: (left: Color, right: Color)

    var body: some View {
        VStack(spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                value(row.left, note: row.leftNote, best: row.lead < 0, alignment: .leading)
                Text(row.label)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
                    .frame(width: facts ? 84 : 104)
                value(row.right, note: row.rightNote, best: row.lead > 0, alignment: .trailing)
            }
            if !facts, let share = row.share {
                DuelBar(share: share, lead: row.lead, tints: tints)
            }
        }
        .padding(.vertical, 10)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(row.label): \(row.left), \(row.right)")
    }

    private func value(_ text: String, note: String, best: Bool, alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 1) {
            Text(text)
                .font(facts ? .subheadline : .body.weight(best ? .bold : .regular))
                .monospacedDigit()
                .foregroundStyle(text == "–" ? .tertiary : .primary)
                .multilineTextAlignment(alignment == .leading ? .leading : .trailing)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
            if !note.isEmpty {
                Text(note).font(.caption2.weight(.medium)).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: alignment == .leading ? .leading : .trailing)
    }
}

/// A bar in two parts that meet where the two figures do: the better one in its player's colour.
private struct DuelBar: View {
    let share: Double
    let lead: Int
    let tints: (left: Color, right: Color)
    var height: CGFloat = 4
    /// Both parts in colour, whoever leads.
    var both = false

    var body: some View {
        GeometryReader { proxy in
            let gap: CGFloat = 3
            let room = max(proxy.size.width - gap, 0)
            let first = min(max(room * share, height), max(room - height, height))
            HStack(spacing: gap) {
                Capsule().fill(both || lead < 0 ? AnyShapeStyle(tints.left) : AnyShapeStyle(.primary.opacity(0.14))).frame(width: first)
                Capsule().fill(both || lead > 0 ? AnyShapeStyle(tints.right) : AnyShapeStyle(.primary.opacity(0.14)))
            }
        }
        .frame(height: height)
    }
}
