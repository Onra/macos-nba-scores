import LeagueKit
import NBAKit
import NHLKit
import SwiftUI

/// On top of a day's scores, the way to what stood out in it.
struct NHLDayLink: View {
    let day: String
    @Environment(AppModel.self) private var model
    @Environment(NHLModel.self) private var nhl
    @Environment(\.pane) private var pane

    var body: some View {
        let finished = (nhl.games[day] ?? []).count { $0.game.state == .post }
        PaneLink(value: Route.nhl(.day(day))) {
            HStack(spacing: 12) {
                Image(systemName: "sparkles")
                    .font(.title3)
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(LinearGradient(colors: [.indigo, .purple], startPoint: .topLeading, endPoint: .bottomTrailing),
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
                if pane?.selected == .nhl(.day(day)) {
                    RoundedRectangle(cornerRadius: Theme.cardRadius).strokeBorder(.tint, lineWidth: 2)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .task(id: day) { await nhl.load(day) }
    }
}

/// What stood out in the games of a day: the favourite teams' results, the skaters with two points or
/// more, the shutouts, the busiest goalies, the games that went past sixty minutes, and every result.
struct NHLDayView: View {
    let day: String
    @Environment(AppModel.self) private var model
    @Environment(NHLModel.self) private var nhl
    /// In no-spoiler mode, the day was asked for.
    @State private var revealed = false

    var body: some View {
        let recap = nhl.recap(day)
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
                        list("Your teams", recap.games.filter { model.isFavorite(team: $0.game.away.team.id) || model.isFavorite(team: $0.game.home.team.id) })
                        feats("Top scorers", recap.scorers)
                        feats(recap.shutouts.count == 1 ? "Shutout" : "Shutouts", recap.shutouts)
                        feats("Most saves", recap.goalies)
                        list("Overtime and shootouts", recap.extraTime, margin: true)
                        list("One-goal games", recap.close)
                        list("Widest win", recap.blowout.map { [$0] } ?? [], margin: true)
                        list("Every result", recap.games)
                    }
                } else {
                    LoadingView(failed: nhl.failedDays.contains(day)) { await nhl.fetchRecap(day) }
                }
            }
            .padding(.horizontal, Theme.margin)
            .padding(.bottom, 24)
        }
        .background(Theme.page)
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await nhl.fetchRecap(day) }
        .task(id: day) { await nhl.fetchRecap(day) }
    }

    private func title(_ recap: NHLDayRecap?) -> some View {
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

    @ViewBuilder private func feats(_ title: String, _ list: [NHLFeat]) -> some View {
        if !list.isEmpty {
            section(title) { Rows(list) { NHLFeatRow(feat: $0) } }
        }
    }

    @ViewBuilder private func list(_ title: String, _ games: [NHLGame], margin: Bool = false) -> some View {
        if !games.isEmpty {
            section(title) {
                Rows(games) { ResultRow(game: $0.game, margin: margin, route: .nhl(.game($0.id))) }
            }
        }
    }

    private func section(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(spacing: 10) {
            SectionTitle(title)
            content().modifier(InsetCard())
        }
    }
}

/// A player's line of the day. He opens his card.
struct NHLFeatRow: View {
    let feat: NHLFeat

    var body: some View {
        PaneLink(value: Route.nhl(.player(feat.athlete))) {
            HStack(spacing: 10) {
                Headshot(url: URL(string: "https://a.espncdn.com/i/headshots/nhl/players/full/\(feat.athlete).png"), size: 40)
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

/// The page of an NHL route.
struct NHLRouteView: View {
    let route: NHLRoute
    @Environment(NHLModel.self) private var nhl

    var body: some View {
        switch route {
        case .game(let id): NHLGameView(id: id)
        case .team(let id): NHLTeamView(id: id)
        case .player(let id): AthleteView(id: id).environment(nhl as LeagueStore)
        case .day(let day): NHLDayView(day: day)
        }
    }
}
