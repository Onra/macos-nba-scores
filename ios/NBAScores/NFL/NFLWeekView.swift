import NBAKit
import NFLKit
import SwiftUI

/// On top of a week's scores, the way to what stood out in it.
struct NFLWeekLink: View {
    let week: String
    @Environment(AppModel.self) private var model
    @Environment(NFLModel.self) private var nfl
    @Environment(\.pane) private var pane

    var body: some View {
        let games = nfl.recapGames(week) ?? []
        let finished = games.count { $0.game.state == .post }
        PaneLink(value: nfl.route(.week(week))) {
            HStack(spacing: 12) {
                Image(systemName: "sparkles")
                    .font(.title3)
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(LinearGradient(colors: [.blue, .indigo], startPoint: .topLeading, endPoint: .bottomTrailing),
                                in: .rect(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(nfl.week(week)?.label ?? "The week") in brief").font(.subheadline.weight(.bold))
                    // What the week is, never what happened in it.
                    Text(finished > 0 ? "\(NFLDates.span(games)) · \(finished == 1 ? "1 game" : "\(finished) games")" : NFLDates.span(games))
                        .font(.caption).foregroundStyle(.secondary)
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
                if pane?.selected == nfl.route(.week(week)) {
                    RoundedRectangle(cornerRadius: Theme.cardRadius).strokeBorder(.tint, lineWidth: 2)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .task(id: week) { await nfl.load(week) }
    }
}

/// What stood out in the games of a week: the favourite teams' results, the best passers, runners and
/// receivers, the feats, the close games, the widest win, and every result.
struct NFLWeekView: View {
    let week: String
    @Environment(AppModel.self) private var model
    @Environment(NFLModel.self) private var nfl
    /// In no-spoiler mode, the week was asked for.
    @State private var revealed = false

    var body: some View {
        let recap = nfl.recap(week)
        ScrollView {
            VStack(spacing: 18) {
                title(recap)
                if model.noSpoilers, !revealed {
                    SpoilerCover(title: "The week's results are hidden", button: "Show the week") {
                        withAnimation(.snappy) { revealed = true }
                    }
                } else if let recap {
                    if recap.games.isEmpty {
                        ContentUnavailableView("No game is over yet", systemImage: "moon.zzz").padding(.top, 30)
                    } else {
                        favourites(recap)
                        best("Top passers", recap.passers)
                        best("Top rushers", recap.rushers)
                        best("Top receivers", recap.receivers)
                        feats(recap)
                        games(recap)
                    }
                } else {
                    LoadingView(failed: nfl.failedWeeks.contains(week)) { await nfl.fetchRecap(week) }
                }
            }
            .padding(.horizontal, Theme.margin)
            .padding(.bottom, 24)
        }
        .background(Theme.page)
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await nfl.fetchRecap(week) }
        .task(id: week) { await nfl.fetchRecap(week) }
    }

    private func title(_ recap: WeekRecap?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(nfl.week(week)?.label ?? "The week") in brief").font(.largeTitle.weight(.bold))
            HStack(spacing: 6) {
                Text(NFLDates.span(nfl.games[week] ?? []))
                // The summaries come one by one: the lists fill as they do.
                if let recap, recap.counted < recap.games.count, !(model.noSpoilers && !revealed) {
                    Text("· \(recap.counted) of \(recap.games.count) games read")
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

    @ViewBuilder private func favourites(_ recap: WeekRecap) -> some View {
        let games = recap.games.filter { model.isFavorite(team: $0.game.away.team.id) || model.isFavorite(team: $0.game.home.team.id) }
        if !games.isEmpty {
            section("Your teams") { Rows(games) { result($0) } }
        }
    }

    @ViewBuilder private func best(_ title: String, _ feats: [NFLFeat]) -> some View {
        if !feats.isEmpty {
            section(title) {
                Rows(Array(feats.enumerated()).map { Ranked(rank: $0.offset + 1, feat: $0.element) }) { item in
                    NFLFeatRow(feat: item.feat, rank: item.rank)
                }
            }
        }
    }

    @ViewBuilder private func feats(_ recap: WeekRecap) -> some View {
        let others = [("Most touchdowns", recap.scorer), ("Most tackles", recap.tackler), ("Most sacks", recap.sacker),
                      ("Longest field goal", recap.kicker)].compactMap { title, feat in
            feat.map { Titled(title: title, feat: $0) }
        }
        if !others.isEmpty {
            section("Also") { Rows(others) { NFLFeatRow(feat: $0.feat, caption: $0.title) } }
        }
    }

    @ViewBuilder private func games(_ recap: WeekRecap) -> some View {
        if !recap.close.isEmpty {
            section("Down to the wire") { Rows(recap.close) { result($0, margin: true) } }
        }
        if let blowout = recap.blowout {
            section("Widest win") { result(blowout, margin: true) }
        }
        section("Every result") { Rows(recap.games) { result($0) } }
    }

    private func result(_ game: NFLGame, margin: Bool = false) -> some View {
        ResultRow(game: game.game, margin: margin, route: nfl.route(.game(game.id)))
    }

    private func section(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(spacing: 10) {
            SectionTitle(title)
            content().modifier(InsetCard())
        }
    }

    private struct Ranked: Identifiable {
        let rank: Int
        let feat: NFLFeat
        var id: String { feat.id }
    }

    private struct Titled: Identifiable {
        let title: String
        let feat: NFLFeat
        var id: String { title }
    }
}

/// A player's line of the week. He opens his card.
struct NFLFeatRow: View {
    let feat: NFLFeat
    @Environment(NFLModel.self) private var nfl
    var rank: Int?
    /// What the line is here for, when the list does not say: "Most tackles".
    var caption = ""

    var body: some View {
        PaneLink(value: nfl.route(.player(feat.athlete))) {
            HStack(spacing: 10) {
                if let rank {
                    Text("\(rank)").font(.footnote.weight(.semibold)).monospacedDigit().foregroundStyle(.secondary)
                        .frame(width: 14)
                }
                Headshot(url: URL(string: "https://a.espncdn.com/i/headshots/nfl/players/full/\(feat.athlete).png"), size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Text(feat.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                        Logo(feat.team, size: 16)
                        Text(feat.won ? "W" : "L")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(feat.won ? .green : .secondary)
                    }
                    Text(feat.line).font(.caption).monospacedDigit().foregroundStyle(.secondary).lineLimit(1)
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
        .disabled(feat.athlete.isEmpty)
    }
}
