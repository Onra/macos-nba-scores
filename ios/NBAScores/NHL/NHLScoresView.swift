import LeagueKit
import NBAKit
import NHLKit
import SwiftUI

/// Hockey's scores: the days of the season, each with its games.
struct NHLScoresView: View {
    @Environment(NHLModel.self) private var nhl

    var body: some View {
        DayScoresView(store: nhl) { NHLDayPage(day: $0) }
    }
}

/// One day: its games in the order they are played, the favourite teams' first.
private struct NHLDayPage: View {
    let day: String
    @Environment(AppModel.self) private var model
    @Environment(NHLModel.self) private var nhl

    /// The day whose summary this page leads to: its own once a game of it is over, and on the day the
    /// scores open on, the day before until then.
    private var recap: String? {
        if nhl.games[day]?.contains(where: { $0.game.state == .post }) == true { return day }
        return day == nhl.currentDay ? nhl.recapDay : nil
    }

    private var ordered: [NHLGame]? {
        guard let list = nhl.games[day] else { return nil }
        func favourite(_ game: NHLGame) -> Bool {
            model.isFavorite(team: game.game.away.team.id) || model.isFavorite(team: game.game.home.team.id)
        }
        let pinned = list.filter(favourite)
        return pinned.isEmpty ? list : pinned + list.filter { !favourite($0) }
    }

    var body: some View {
        ScrollView {
            if let told = recap {
                NHLDayLink(day: told).padding(.horizontal, Theme.margin).padding(.top, 2).padding(.bottom, 6)
            }
            // The news of the league, which give results away: not in no-spoiler mode.
            if day == nhl.currentDay, !nhl.headlines.isEmpty, !model.noSpoilers {
                HeadlineStrip(articles: nhl.headlines).padding(.top, 2).padding(.bottom, 4)
            }
            if let games = ordered {
                if games.isEmpty {
                    ContentUnavailableView("No games", systemImage: "moon.zzz",
                                           description: Text("Nothing is scheduled on \(GameDay.label(day))."))
                        .padding(.top, 60)
                } else {
                    LazyVStack(spacing: 10) {
                        Text(subtitle(games))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 4)
                        ForEach(games) { NHLGameCard(game: $0) }
                    }
                    .padding(.horizontal, Theme.margin)
                    .padding(.top, 4)
                    .padding(.bottom, 24)
                }
            } else {
                LoadingView(failed: nhl.failedDays.contains(day)) { await nhl.load(day, force: true) }
                    .padding(.top, 40)
            }
        }
        .refreshable { await nhl.load(day, force: true) }
        .task(id: day) { await nhl.load(day) }
    }

    /// "Regular season · 13 games"
    private func subtitle(_ games: [NHLGame]) -> String {
        let count = games.count == 1 ? "1 game" : "\(games.count) games"
        let phase = [1: "Preseason", 2: "Regular season", 3: "Playoffs"][games[0].game.seasonType] ?? ""
        return phase.isEmpty ? count : "\(phase) · \(count)"
    }
}

/// A game of the day: the two teams on the left, its status on the right, and once it is over the
/// goalies it is put down to.
struct NHLGameCard: View {
    let game: NHLGame
    @Environment(AppModel.self) private var model
    @Environment(NHLModel.self) private var nhl
    @Environment(\.pane) private var pane

    private static let sideWidth: CGFloat = 80

    /// In no-spoiler mode, the result stays hidden until it is asked for on the game's page.
    private var hidden: Bool { model.spoils(game.game) }

    var body: some View {
        PaneLink(value: Route.nhl(.game(game.id))) {
            VStack(alignment: .leading, spacing: 8) {
                marks
                HStack(spacing: 12) {
                    VStack(spacing: 8) {
                        TeamRow(game: game.game, side: game.game.away, hidden: hidden)
                        TeamRow(game: game.game, side: game.game.home, hidden: hidden)
                    }
                    Rectangle().fill(.separator).frame(width: 1).padding(.vertical, 2)
                    side.frame(width: NHLGameCard.sideWidth)
                }
                goalies
            }
            .padding(.vertical, 12)
            .padding(.horizontal, 14)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .background(Theme.card, in: .rect(cornerRadius: Theme.cardRadius))
        .overlay {
            if pane?.selected == .nhl(.game(game.id)) {
                RoundedRectangle(cornerRadius: Theme.cardRadius).strokeBorder(.tint, lineWidth: 2)
            }
        }
        // Above the link, so that a tap on it does not open the game.
        .overlay(alignment: .topTrailing) {
            if game.game.state == .post {
                RecapButton(busy: nhl.openingRecap == game.id, hint: "Opens the game's highlights on YouTube") {
                    Task { await nhl.openRecap(game.id) }
                }
                .frame(width: NHLGameCard.sideWidth)
                .padding(.trailing, 14)
                .padding(.top, (hasMarks ? 12 + 22 : 12) + 32)
            }
        }
    }

    private var note: String {
        [game.round, game.game.seasonType == 3 ? game.game.note : ""].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// Both teams win six games in ten.
    private var topTeams: Bool { Tonight.reasons(game.game).contains("Top teams") }
    private var hasMarks: Bool { !note.isEmpty || Tonight.decentHour(game.game) || topTeams }

    /// Above the teams: the round of a playoff game, and what makes a game to come stand out.
    @ViewBuilder private var marks: some View {
        if hasMarks {
            HStack(spacing: 6) {
                if !note.isEmpty {
                    Text(hidden ? game.round : note).font(.caption.weight(.medium)).foregroundStyle(.secondary).lineLimit(1)
                }
                if Tonight.decentHour(game.game) { GameMark(text: "Early face-off", symbol: "clock", color: .green) }
                if topTeams { GameMark(text: "Top teams", symbol: nil, color: model.sport.tint) }
                Spacer(minLength: 0)
            }
            .frame(height: 14)
        }
    }

    private var side: some View {
        VStack(spacing: 4) {
            GameStatus(game: game.game, hidden: hidden)
            // The room of the recap button, which sits above the link.
            if game.game.state == .post { RecapButton {}.hidden() }
            if !game.game.network.isEmpty, game.game.state != .post {
                Text(game.game.network).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
            }
            FrenchChannel(game: game.game, sport: .nhl)
            if game.game.state == .pre, !game.game.odds.isEmpty {
                Text(game.game.odds).font(.caption2).monospacedDigit().foregroundStyle(.tertiary).lineLimit(1)
            }
        }
        .minimumScaleFactor(0.8)
        .frenchGuide(for: game.game)
    }

    /// Under the teams, once the game is over: the goalie who won it and the one who lost it.
    @ViewBuilder private var goalies: some View {
        if !hidden, game.game.state == .post, game.win != nil || game.loss != nil {
            let text = [("W", game.win), ("L", game.loss)].compactMap { label, goalie in
                goalie.map { "\(label): \($0.name)" + ($0.line.isEmpty ? "" : " (\($0.line))") }
            }
            .joined(separator: " · ")
            Text(text).font(.caption).monospacedDigit().foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
        }
    }
}
