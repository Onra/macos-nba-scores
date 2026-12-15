import LeagueKit
import MLBKit
import NBAKit
import SwiftUI

/// On top of a day's scores, the way to what stood out in it.
struct MLBDayLink: View {
    let day: String
    @Environment(AppModel.self) private var model
    @Environment(MLBModel.self) private var mlb
    @Environment(\.pane) private var pane

    var body: some View {
        let finished = (mlb.games[day] ?? []).count { $0.game.state == .post }
        PaneLink(value: Route.mlb(.day(day))) {
            HStack(spacing: 12) {
                Image(systemName: "sparkles")
                    .font(.title3)
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(LinearGradient(colors: [.green, .teal], startPoint: .topLeading, endPoint: .bottomTrailing),
                                in: .rect(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 2) {
                    Text("The day in brief").font(.subheadline.weight(.bold))
                    // What the day is, never what happened in it.
                    Text(finished > 0 ? "\(GameDay.label(day)) · \(finished == 1 ? "1 game" : "\(finished) games")" : GameDay.label(day))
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
                if pane?.selected == .mlb(.day(day)) {
                    RoundedRectangle(cornerRadius: Theme.cardRadius).strokeBorder(.tint, lineWidth: 2)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .task(id: day) { await mlb.load(day) }
    }
}

/// What stood out in the games of a day: the favourite teams' results, the home runs, the batters with
/// three hits or more, the best starts, the close games, the shutouts, and every result.
struct MLBDayView: View {
    let day: String
    @Environment(AppModel.self) private var model
    @Environment(MLBModel.self) private var mlb
    /// In no-spoiler mode, the day was asked for.
    @State private var revealed = false

    var body: some View {
        let recap = mlb.recap(day)
        ScrollView {
            VStack(spacing: 18) {
                title(recap)
                if model.noSpoilers, !revealed {
                    SpoilerCover(title: "The day's results are hidden", button: "Show the day") {
                        withAnimation(.snappy) { revealed = true }
                    }
                } else if let recap {
                    if recap.games.isEmpty {
                        ContentUnavailableView("No game is over yet", systemImage: "moon.zzz").padding(.top, 30)
                    } else {
                        favourites(recap)
                        feats("Home runs", recap.homers)
                        feats("Hot bats", recap.hitters)
                        feats("Best starts", recap.pitchers)
                        games(recap)
                    }
                } else {
                    LoadingView(failed: mlb.failedDays.contains(day)) { await mlb.fetchRecap(day) }
                }
            }
            .padding(.horizontal, Theme.margin)
            .padding(.bottom, 24)
        }
        .background(Theme.page)
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await mlb.fetchRecap(day) }
        .task(id: day) { await mlb.fetchRecap(day) }
    }

    private func title(_ recap: MLBDayRecap?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("The day in brief").font(.largeTitle.weight(.bold))
            HStack(spacing: 6) {
                Text(GameDay.label(day))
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

    @ViewBuilder private func favourites(_ recap: MLBDayRecap) -> some View {
        let games = recap.games.filter { model.isFavorite(team: $0.game.away.team.id) || model.isFavorite(team: $0.game.home.team.id) }
        if !games.isEmpty {
            section("Your teams") { Rows(games) { result($0) } }
        }
    }

    @ViewBuilder private func feats(_ title: String, _ list: [MLBFeat]) -> some View {
        if !list.isEmpty {
            section(title) { Rows(list) { MLBFeatRow(feat: $0) } }
        }
    }

    @ViewBuilder private func games(_ recap: MLBDayRecap) -> some View {
        if !recap.close.isEmpty {
            section("Down to the wire") { Rows(recap.close) { result($0, margin: true) } }
        }
        if !recap.shutouts.isEmpty {
            section(recap.shutouts.count == 1 ? "Shutout" : "Shutouts") { Rows(recap.shutouts) { result($0) } }
        }
        if let blowout = recap.blowout {
            section("Widest win") { result(blowout, margin: true) }
        }
        section("Every result") { Rows(recap.games) { result($0) } }
    }

    private func result(_ game: MLBGame, margin: Bool = false) -> some View {
        ResultRow(game: game.game, margin: margin, route: .mlb(.game(game.id)))
    }

    private func section(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(spacing: 10) {
            SectionTitle(title)
            content().modifier(InsetCard())
        }
    }
}

/// A player's line of the day. He opens his card.
struct MLBFeatRow: View {
    let feat: MLBFeat

    var body: some View {
        PaneLink(value: Route.mlb(.player(feat.athlete))) {
            HStack(spacing: 10) {
                Headshot(url: URL(string: "https://a.espncdn.com/i/headshots/mlb/players/full/\(feat.athlete).png"), size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Text(feat.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                        Logo(feat.team, size: 16)
                        Text(feat.won ? "W" : "L")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(feat.won ? .green : .secondary)
                    }
                    Text(feat.line).font(.caption).monospacedDigit().foregroundStyle(.secondary).lineLimit(1)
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
