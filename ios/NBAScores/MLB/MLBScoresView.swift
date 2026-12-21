import LeagueKit
import MLBKit
import NBAKit
import SwiftUI

/// Baseball's scores: the days of the season, each with its games.
struct MLBScoresView: View {
    @Environment(MLBModel.self) private var mlb

    var body: some View {
        DayScoresView(store: mlb) { MLBDayPage(day: $0) }
    }
}

/// One day: its games in the order they are played, the favourite teams' first.
private struct MLBDayPage: View {
    let day: String
    @Environment(AppModel.self) private var model
    @Environment(MLBModel.self) private var mlb

    /// The day whose summary this page leads to: its own once a game of it is over, and on the day the
    /// scores open on, the day before until then.
    private var recap: String? {
        if mlb.games[day]?.contains(where: { $0.game.state == .post }) == true { return day }
        return day == mlb.currentDay ? mlb.recapDay : nil
    }

    private var ordered: [MLBGame]? {
        guard let list = mlb.games[day] else { return nil }
        func favourite(_ game: MLBGame) -> Bool {
            model.isFavorite(team: game.game.away.team.id) || model.isFavorite(team: game.game.home.team.id)
        }
        let pinned = list.filter(favourite)
        return pinned.isEmpty ? list : pinned + list.filter { !favourite($0) }
    }

    var body: some View {
        ScrollView {
            if let told = recap {
                MLBDayLink(day: told).padding(.horizontal, Theme.margin).padding(.top, 2).padding(.bottom, 6)
            }
            // The news of the league, which give results away: not in no-spoiler mode.
            if day == mlb.currentDay, !mlb.headlines.isEmpty, !model.noSpoilers {
                HeadlineStrip(articles: mlb.headlines).padding(.top, 2).padding(.bottom, 4)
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
                        ForEach(games) { MLBGameCard(game: $0) }
                    }
                    .padding(.horizontal, Theme.margin)
                    .padding(.top, 4)
                    .padding(.bottom, 24)
                }
            } else {
                LoadingView(failed: mlb.failedDays.contains(day)) { await mlb.load(day, force: true) }
                    .padding(.top, 40)
            }
        }
        .refreshable { await mlb.load(day, force: true) }
        .task(id: day) { await mlb.load(day) }
    }

    /// "Regular season · 15 games"
    private func subtitle(_ games: [MLBGame]) -> String {
        let count = games.count == 1 ? "1 game" : "\(games.count) games"
        let phase = [1: "Spring training", 2: "Regular season", 3: "Playoffs"][games[0].game.seasonType] ?? ""
        return phase.isEmpty ? count : "\(phase) · \(count)"
    }
}

/// A game of the day: the two teams on the left, its status on the right, and under them the pitchers:
/// those expected to start, or those the game is put down to.
struct MLBGameCard: View {
    let game: MLBGame
    @Environment(AppModel.self) private var model
    @Environment(MLBModel.self) private var mlb
    @Environment(\.pane) private var pane

    private static let sideWidth: CGFloat = 80

    /// In no-spoiler mode, the result stays hidden until it is asked for on the game's page.
    private var hidden: Bool { model.spoils(game.game) }

    var body: some View {
        PaneLink(value: Route.mlb(.game(game.id))) {
            VStack(alignment: .leading, spacing: 8) {
                marks
                HStack(spacing: 12) {
                    VStack(spacing: 8) {
                        TeamRow(game: game.game, side: game.game.away, hidden: hidden)
                        TeamRow(game: game.game, side: game.game.home, hidden: hidden)
                    }
                    Rectangle().fill(.separator).frame(width: 1).padding(.vertical, 2)
                    side.frame(width: MLBGameCard.sideWidth)
                }
                pitchers
            }
            .padding(.vertical, 12)
            .padding(.horizontal, 14)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .background(Theme.card, in: .rect(cornerRadius: Theme.cardRadius))
        .overlay {
            if pane?.selected == .mlb(.game(game.id)) {
                RoundedRectangle(cornerRadius: Theme.cardRadius).strokeBorder(.tint, lineWidth: 2)
            }
        }
        // Above the link, so that a tap on it does not open the game.
        .overlay(alignment: .topTrailing) {
            if game.game.state == .post {
                RecapButton(busy: mlb.openingRecap == game.id, hint: MLBGameCard.recapHint) {
                    Task { await mlb.openRecap(game.id) }
                }
                .frame(width: MLBGameCard.sideWidth)
                .padding(.trailing, 14)
                .padding(.top, recapTop)
            }
        }
    }

    static let recapHint = "Opens the game's highlights on YouTube"

    /// Where the recap button stands: under the status, whatever stands above the teams.
    private var recapTop: CGFloat { (hasMarks ? 12 + 22 : 12) + 32 }

    private var note: String {
        [game.round, game.game.seasonType == 3 ? game.game.note : ""].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private var hasMarks: Bool { !note.isEmpty || Tonight.decentHour(game.game) || topTeams }

    /// Both teams win six games in ten.
    private var topTeams: Bool { Tonight.reasons(game.game).contains("Top teams") }

    /// Above the teams: the round of a playoff game, and what makes a game to come stand out.
    @ViewBuilder private var marks: some View {
        if hasMarks {
            HStack(spacing: 6) {
                if !note.isEmpty {
                    Text(hidden ? game.round : note).font(.caption.weight(.medium)).foregroundStyle(.secondary).lineLimit(1)
                }
                if Tonight.decentHour(game.game) { GameMark(text: "Early first pitch", symbol: "clock", color: .green) }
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
            FrenchChannel(game: game.game, sport: .mlb)
            if game.game.state == .pre, !game.game.odds.isEmpty {
                Text(game.game.odds).font(.caption2).monospacedDigit().foregroundStyle(.tertiary).lineLimit(1)
            }
        }
        .minimumScaleFactor(0.8)
        .frenchGuide(for: game.game)
    }

    /// Under the teams: the bases and the count while the game is played, the starters before it, the
    /// pitchers of the decision after it.
    @ViewBuilder private var pitchers: some View {
        if hidden {
            EmptyView()
        } else if let diamond = game.diamond {
            HStack(spacing: 8) {
                Bases(diamond: diamond)
                Text(diamond.count).font(.caption.weight(.medium)).monospacedDigit().foregroundStyle(.secondary)
                if !diamond.batter.isEmpty {
                    Text("· \(diamond.batter) at bat").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
        } else if game.game.state == .pre, game.awayStarter != nil || game.homeStarter != nil {
            line([("", game.awayStarter), ("vs", game.homeStarter)])
        } else if game.game.state == .post, game.win != nil || game.loss != nil {
            line([("W", game.win), ("L", game.loss), ("SV", game.save)])
        }
    }

    private func line(_ parts: [(String, Pitcher?)]) -> some View {
        let text = parts.compactMap { label, pitcher -> String? in
            guard let pitcher else { return label == "vs" ? "vs TBD" : nil }
            let detail = pitcher.line.isEmpty ? "" : " (\(pitcher.line))"
            return "\(label.isEmpty ? "" : label + (label == "vs" ? " " : ": "))\(pitcher.name)\(detail)"
        }
        .joined(separator: parts.first?.0 == "W" ? " · " : " ")
        return Text(text).font(.caption).monospacedDigit().foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
    }
}

/// The three bases as a diamond, the ones with a runner filled.
struct Bases: View {
    let diamond: Diamond
    var size: CGFloat = 9

    var body: some View {
        ZStack {
            base(diamond.second).offset(y: -size * 0.75)
            base(diamond.third).offset(x: -size * 0.75)
            base(diamond.first).offset(x: size * 0.75)
        }
        .frame(width: size * 2.6, height: size * 2)
        .accessibilityLabel("Runners on: \([diamond.first ? "first" : "", diamond.second ? "second" : "", diamond.third ? "third" : ""].filter { !$0.isEmpty }.joined(separator: ", "))")
    }

    private func base(_ on: Bool) -> some View {
        Rectangle()
            .fill(on ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary.opacity(0.15)))
            .frame(width: size, height: size)
            .rotationEffect(.degrees(45))
    }
}
