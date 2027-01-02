import LeagueKit
import NBAKit
import SoccerKit
import SwiftUI

/// Two players of the same sport side by side over the whole screen: who they are, then figure by
/// figure who has the better of it.
struct TVComparePage: View {
    let sport: Sport
    @State private var left: String
    @State private var right: String
    @State private var picking = false
    @Environment(AppModel.self) private var model

    init(key: CompareKey) {
        sport = key.sport
        _left = State(initialValue: key.a)
        _right = State(initialValue: key.b)
    }

    var body: some View {
        let a = contender(left), b = contender(right)
        Group {
            if let a, let b, let comparison = comparison() {
                let tints = CompareView.tints(a.colors, b.colors, dark: true)
                TVPage {
                    header(a, b, tally: comparison.tally, tints: tints)
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: TVLayout.gap, alignment: .top), GridItem(.flexible(), alignment: .top)],
                              spacing: TVLayout.gap) {
                        ForEach(comparison.sections) { section($0, a: a, b: b, tints: tints) }
                    }
                    .tvMargins()
                }
            } else {
                TVLoading(failed: failed(left) || failed(right)) {
                    await load(left, force: true)
                    await load(right, force: true)
                }
            }
        }
        .fullScreenCover(isPresented: $picking) {
            TVComparePicker(sport: sport, me: left, name: a?.name ?? "") { right = $0.target }
        }
        .task(id: [left, right]) {
            async let first: Void = load(left)
            await load(right)
            await first
        }
    }

    // MARK: The top of the page

    private func header(_ a: Contender, _ b: Contender, tally: (left: Int, right: Int), tints: (left: Color, right: Color)) -> some View {
        VStack(spacing: 30) {
            HStack(alignment: .center, spacing: 40) {
                side(a, tint: tints.left, led: tally.left)
                VStack(spacing: 6) {
                    Text("VS").font(.title3.weight(.heavy))
                    Text("Figures led").font(.caption).foregroundStyle(.secondary)
                }
                side(b, tint: tints.right, led: tally.right)
            }
            HStack(spacing: 20) {
                Button { withAnimation { (left, right) = (right, left) } } label: { Label("Swap sides", systemImage: "arrow.left.arrow.right") }
                Button { picking = true } label: { Label("Another player", systemImage: "person.crop.circle.badge.plus") }
            }
        }
        .padding(.top, 50)
        .frame(maxWidth: .infinity)
        .focusSection()
    }

    private func side(_ player: Contender, tint: Color, led: Int) -> some View {
        NavigationLink(value: player.route) {
            HStack(spacing: 26) {
                Headshot(url: player.headshot, size: 170)
                VStack(alignment: .leading, spacing: 6) {
                    Text(player.name).font(.headline).lineLimit(2).multilineTextAlignment(.leading)
                    Text(player.tag).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    HStack(spacing: 10) {
                        Logo(url: player.logo, size: 34)
                        Text(player.team).font(.callout).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Circle().fill(tint).frame(width: 16, height: 16)
                        Text("\(led)").font(.title3.weight(.bold)).monospacedDigit()
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(26)
            .frame(width: 640, height: 250)
        }
        .buttonStyle(.card)
    }

    // MARK: A section

    private func section(_ section: Comparison.Section, a: Contender, b: Contender, tints: (left: Color, right: Color)) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(section.title).font(.headline)
                Spacer()
                if !section.facts {
                    Text("\(section.tally.left) – \(section.tally.right)").font(.callout.weight(.semibold)).monospacedDigit().foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 10)
            ForEach(section.rows) { row in
                TVStillRow {
                    VStack(spacing: 6) {
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            value(row.left, note: row.leftNote, better: row.lead < 0, alignment: .leading)
                            Text(row.label).font(.caption.weight(.semibold)).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(width: 200)
                            value(row.right, note: row.rightNote, better: row.lead > 0, alignment: .trailing)
                        }
                        if let share = row.share {
                            GeometryReader { proxy in
                                HStack(spacing: 4) {
                                    Capsule().fill(tints.left).frame(width: max(6, (proxy.size.width - 4) * share))
                                    Capsule().fill(tints.right)
                                }
                            }
                            .frame(height: 6)
                        }
                    }
                }
            }
        }
        .padding(.vertical, 20)
        .padding(.horizontal, 8)
        .modifier(TVPane())
        .focusSection()
    }

    private func value(_ text: String, note: String, better: Bool, alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 0) {
            Text(text).font(.body.weight(better ? .bold : .regular)).monospacedDigit().lineLimit(2)
                .multilineTextAlignment(alignment == .leading ? .leading : .trailing)
            if !note.isEmpty { Text(note).font(.caption2).foregroundStyle(.secondary).lineLimit(1) }
        }
        .frame(maxWidth: .infinity, alignment: alignment == .leading ? .leading : .trailing)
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
}

/// The search for the player to compare with, over the screen: the keyboard of tvOS, and what it finds.
struct TVComparePicker: View {
    let sport: Sport
    let me: String
    let name: String
    let pick: (SearchResult) -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var found: [SearchResult] = []
    @State private var searching = false

    var body: some View {
        let typed = query.trimmingCharacters(in: .whitespaces).count >= 2
        let shown = (typed ? found : model.knownPlayers(sport)).filter { $0.target != me }
        NavigationStack {
            ScrollView {
                if shown.isEmpty {
                    if searching {
                        ProgressView().frame(maxWidth: .infinity, minHeight: 300)
                    } else if typed {
                        ContentUnavailableView.search(text: query)
                    } else {
                        ContentUnavailableView("Compare \(name) with…", systemImage: "person.line.dotted.person.fill",
                                               description: Text("Search a player of the \(sport.name)."))
                    }
                } else {
                    LazyVGrid(columns: Array(repeating: GridItem(.fixed(280), spacing: TVLayout.gap), count: 5), spacing: 50) {
                        ForEach(shown) { result in
                            Button {
                                pick(result)
                                dismiss()
                            } label: {
                                VStack(spacing: 14) {
                                    Headshot(url: result.image, size: 160)
                                    Text(result.name).font(.callout.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                                    Text(result.subtitle.isEmpty ? " " : result.subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                }
                                .padding(22)
                                .frame(width: 280, height: 300)
                            }
                            .buttonStyle(.card)
                        }
                    }
                    .padding(.vertical, 40)
                }
            }
            .searchable(text: $query, prompt: "\(sport.name) players")
        }
        .task(id: query) {
            guard typed else { found = []; return }
            searching = true
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            let results = await model.findPlayers(query, sport: sport)
            guard !Task.isCancelled else { return }
            found = results
            searching = false
        }
    }
}
