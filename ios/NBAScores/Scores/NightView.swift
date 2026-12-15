import NBAKit
import SwiftUI

/// On top of today's scores, the way to what stood out last night.
struct NightLink: View {
    let day: String
    @Environment(AppModel.self) private var model
    @Environment(\.pane) private var pane

    var body: some View {
        let finished = (model.games[day] ?? []).count { $0.state == .post }
        PaneLink(value: Route.night(day)) {
            HStack(spacing: 12) {
                Image(systemName: "moon.stars.fill")
                    .font(.title3)
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(LinearGradient(colors: [.indigo, .purple], startPoint: .topLeading, endPoint: .bottomTrailing),
                                in: .rect(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 2) {
                    Text("The night in brief").font(.subheadline.weight(.bold))
                    Text(subtitle(finished)).font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                if model.noSpoilers {
                    Image(systemName: "eye.slash").font(.footnote).foregroundStyle(.tertiary)
                }
                Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(.tertiary)
            }
            .padding(10)
            .background(Theme.card, in: .rect(cornerRadius: Theme.cardRadius))
            .overlay {
                if pane?.selected == .night(day) {
                    RoundedRectangle(cornerRadius: Theme.cardRadius).strokeBorder(.tint, lineWidth: 2)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    /// "Sun 13 Dec · 6 games": what the night is, never what happened in it.
    private func subtitle(_ finished: Int) -> String {
        let games = finished == 1 ? "1 game" : "\(finished) games"
        return finished > 0 ? "\(GameDay.label(day)) · \(games)" : GameDay.label(day)
    }
}

/// What stood out in the games of a night: the favourite teams' results, the best scorers, the
/// triple-doubles, the close games, and every result.
struct NightView: View {
    let day: String
    @Environment(AppModel.self) private var model
    /// In no-spoiler mode, the night was asked for.
    @State private var revealed = false

    var body: some View {
        let night = model.night(day)
        ScrollView {
            VStack(spacing: 18) {
                title(night)
                if model.noSpoilers, !revealed {
                    SpoilerCover(title: "The night's results are hidden", button: "Show the night") {
                        withAnimation(.snappy) { revealed = true }
                    }
                } else if let night {
                    if night.games.isEmpty {
                        ContentUnavailableView("No game is over yet", systemImage: "moon.zzz").padding(.top, 30)
                    } else {
                        favourites(night)
                        scorers(night)
                        feats(night)
                        close(night)
                        results(night)
                    }
                } else {
                    LoadingView(failed: model.failedDays.contains(day)) { await model.fetchNight(day) }
                }
            }
            .padding(.horizontal, Theme.margin)
            .padding(.bottom, 24)
        }
        .background(Theme.page)
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await model.fetchNight(day) }
        .task(id: day) { await model.fetchNight(day) }
    }

    private func title(_ night: NightRecap?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("The night in brief").font(.largeTitle.weight(.bold))
            HStack(spacing: 6) {
                Text(GameDay.label(day))
                // The box scores come one by one: the lists fill as they do.
                if let night, night.counted < night.games.count, !(model.noSpoilers && !revealed) {
                    Text("· \(night.counted) of \(night.games.count) box scores")
                    ProgressView().controlSize(.mini)
                }
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 4)
        .padding(.top, 4)
    }

    // MARK: Sections

    @ViewBuilder private func favourites(_ night: NightRecap) -> some View {
        let games = night.games.filter(model.isFavorite)
        if !games.isEmpty {
            section("Your teams") { Rows(games) { ResultRow(game: $0) } }
        }
    }

    @ViewBuilder private func scorers(_ night: NightRecap) -> some View {
        if !night.scorers.isEmpty {
            section("Top scorers") {
                Rows(Array(night.scorers.enumerated()).map { Ranked(rank: $0.offset + 1, performance: $0.element) }) { item in
                    PerformanceRow(performance: item.performance, rank: item.rank)
                }
            }
        }
    }

    @ViewBuilder private func feats(_ night: NightRecap) -> some View {
        if !night.tripleDoubles.isEmpty {
            section(night.tripleDoubles.count == 1 ? "Triple-double" : "Triple-doubles") {
                Rows(night.tripleDoubles) { PerformanceRow(performance: $0) }
            }
        }
        let others = [("Most rebounds", night.rebounder), ("Most assists", night.passer)].compactMap { title, feat in
            feat.map { Feat(title: title, performance: $0) }
        }
        if !others.isEmpty {
            section("Also") {
                Rows(others) { PerformanceRow(performance: $0.performance, caption: $0.title) }
            }
        }
    }

    @ViewBuilder private func close(_ night: NightRecap) -> some View {
        if !night.close.isEmpty {
            section("Down to the wire") { Rows(night.close) { ResultRow(game: $0, margin: true) } }
        }
    }

    private func results(_ night: NightRecap) -> some View {
        section("Every result") { Rows(night.games) { ResultRow(game: $0) } }
    }

    private func section(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(spacing: 10) {
            SectionTitle(title)
            content().modifier(InsetCard())
        }
    }

    private struct Ranked: Identifiable {
        let rank: Int
        let performance: Performance
        var id: String { performance.id }
    }

    private struct Feat: Identifiable {
        let title: String
        let performance: Performance
        var id: String { title }
    }
}

/// A player's line of the night. He opens his card.
struct PerformanceRow: View {
    let performance: Performance
    var rank: Int?
    /// What the line is here for, when the list does not say: "Most rebounds".
    var caption = ""

    var body: some View {
        PaneLink(value: Route.player(performance.athlete)) {
            HStack(spacing: 10) {
                if let rank {
                    Text("\(rank)").font(.footnote.weight(.semibold)).monospacedDigit().foregroundStyle(.secondary)
                        .frame(width: 14)
                }
                Headshot(url: URL(string: "https://a.espncdn.com/i/headshots/nba/players/full/\(performance.athlete).png"), size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Text(performance.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                        Logo(performance.team, size: 16)
                        Text(performance.won ? "W" : "L")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(performance.won ? .green : .secondary)
                    }
                    Text(performance.line).font(.caption).monospacedDigit().foregroundStyle(.secondary).lineLimit(1)
                    if !caption.isEmpty {
                        Text(caption).font(.caption2.weight(.semibold)).foregroundStyle(.tint)
                    }
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.caption2.weight(.bold)).foregroundStyle(.tertiary)
            }
            .padding(.vertical, 7)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(performance.athlete.isEmpty)
    }
}

/// A result of the night, the winner in bold. It opens the game, whose result is then known.
struct ResultRow: View {
    let game: Game
    /// Says by how much it was won, and whether in overtime.
    var margin = false
    /// The game's page, when the game is not the NBA's.
    var route: Route?
    @Environment(AppModel.self) private var model

    var body: some View {
        PaneLink(value: route ?? Route.game(game.id)) {
            HStack(spacing: 8) {
                side(game.away)
                Text("–").foregroundStyle(.tertiary)
                side(game.home, logoFirst: false)
                Spacer(minLength: 4)
                if margin {
                    Text(note).font(.caption.weight(.medium)).foregroundStyle(.secondary).lineLimit(1)
                } else if NightRecap.overtime(game) {
                    Text(game.detail.replacingOccurrences(of: "Final/", with: "")).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                }
                Image(systemName: "chevron.right").font(.caption2.weight(.bold)).foregroundStyle(.tertiary)
            }
            .font(.subheadline)
            .monospacedDigit()
            .padding(.vertical, 9)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        // The night was asked for: its games are no longer hidden.
        .simultaneousGesture(TapGesture().onEnded { model.reveal(game.id) })
    }

    private func side(_ side: Side, logoFirst: Bool = true) -> some View {
        let lost = game.lost(side)
        return HStack(spacing: 6) {
            if logoFirst { Logo(side.team, size: 24) }
            Text(logoFirst ? "\(side.team.abbr) \(side.score.map(String.init) ?? "")" : "\(side.score.map(String.init) ?? "") \(side.team.abbr)")
                .fontWeight(lost ? .regular : .bold)
                .foregroundStyle(lost ? .secondary : .primary)
            if !logoFirst { Logo(side.team, size: 24) }
        }
    }

    /// "by 2", "by 4 · OT"
    private var note: String {
        let by = NightRecap.margin(game).map { "by \($0)" } ?? ""
        let extra = NightRecap.overtime(game) ? game.detail.replacingOccurrences(of: "Final/", with: "") : ""
        return [by, extra].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}
