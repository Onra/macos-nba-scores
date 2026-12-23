import LeagueKit
import NBAKit
import SoccerKit
import SwiftUI

/// The page of a route of the Champions League.
struct SoccerRouteView: View {
    let route: SoccerRoute

    var body: some View {
        switch route {
        case .match(let id): SoccerMatchView(id: id)
        case .team(let id): SoccerTeamView(id: id)
        case .player(let id): SoccerPlayerView(id: id)
        }
    }
}

/// The scores of the Champions League: its days of matches, each with its matches.
struct SoccerScoresView: View {
    @Environment(SoccerModel.self) private var ucl

    var body: some View {
        DayScoresView(store: ucl) { SoccerDayPage(day: $0) }
    }
}

/// One day: its matches, under the round they are part of.
private struct SoccerDayPage: View {
    let day: String
    @Environment(AppModel.self) private var model
    @Environment(SoccerModel.self) private var ucl

    var body: some View {
        ScrollView {
            // The news of the league, which give results away: not in no-spoiler mode.
            if day == ucl.currentDay, !ucl.headlines.isEmpty, !model.noSpoilers {
                HeadlineStrip(articles: ucl.headlines).padding(.top, 2).padding(.bottom, 4)
            }
            if let matches = ucl.matches[day] {
                if matches.isEmpty {
                    ContentUnavailableView("No matches", systemImage: "moon.zzz",
                                           description: Text("Nothing is scheduled on \(GameDay.label(day))."))
                        .padding(.top, 60)
                } else {
                    LazyVStack(spacing: 10) {
                        Text(subtitle(matches))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 4)
                        ForEach(matches) { SoccerMatchCard(match: $0) }
                    }
                    .padding(.horizontal, Theme.margin)
                    .padding(.top, 4)
                    .padding(.bottom, 24)
                }
            } else {
                LoadingView(failed: ucl.failedDays.contains(day)) { await ucl.load(day, force: true) }
                    .padding(.top, 40)
            }
        }
        .refreshable { await ucl.load(day, force: true) }
        .task(id: day) { await ucl.load(day) }
    }

    /// "League phase · 9 matches"
    private func subtitle(_ matches: [Match]) -> String {
        let rounds = Set(matches.map(\.round))
        let count = matches.count == 1 ? "1 match" : "\(matches.count) matches"
        return rounds.count == 1 ? "\(rounds.first?.title ?? "") · \(count)" : count
    }
}

/// A match of the day: the home team over the away team on the left, its status on the right.
struct SoccerMatchCard: View {
    let match: Match
    @Environment(AppModel.self) private var model
    @Environment(\.pane) private var pane

    private static let sideWidth: CGFloat = 80

    var body: some View {
        let game = match.game
        // In no-spoiler mode, the result stays hidden until it is asked for on the match's page.
        let hidden = model.spoils(game)
        // In a tie: its leg, and once it is settled, how.
        let note = match.round.knockout ? [match.stage, hidden ? "" : match.outcome].filter { !$0.isEmpty }.joined(separator: " · ") : ""
        PaneLink(value: Route.ucl(.match(match.id))) {
            VStack(alignment: .leading, spacing: 8) {
                if !note.isEmpty {
                    Text(note).font(.caption.weight(.medium)).foregroundStyle(.secondary).lineLimit(1)
                }
                HStack(spacing: 12) {
                    VStack(spacing: 8) {
                        SoccerSideRow(match: match, side: match.home, hidden: hidden)
                        SoccerSideRow(match: match, side: match.away, hidden: hidden)
                    }
                    Rectangle().fill(.separator).frame(width: 1).padding(.vertical, 2)
                    VStack(spacing: 4) {
                        GameStatus(game: game, hidden: hidden)
                        if match.state == "pre", !match.venue.isEmpty {
                            Text(match.venue).font(.caption2).foregroundStyle(.tertiary).lineLimit(2).multilineTextAlignment(.center)
                        }
                    }
                    .minimumScaleFactor(0.8)
                    .frame(width: SoccerMatchCard.sideWidth)
                }
            }
            .padding(.vertical, 12)
            .padding(.horizontal, 14)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .background(Theme.card, in: .rect(cornerRadius: Theme.cardRadius))
        .overlay {
            if pane?.selected == .ucl(.match(match.id)) {
                RoundedRectangle(cornerRadius: Theme.cardRadius).strokeBorder(.tint, lineWidth: 2)
            }
        }
    }
}

/// A team of a match: its crest, its name, its record in the league phase, its goals, and in brackets
/// its penalties when the match went to a shootout.
struct SoccerSideRow: View {
    let match: Match
    let side: MatchSide
    /// The result is kept from the reader: no score, no record, and neither team set apart.
    var hidden = false
    @Environment(AppModel.self) private var model

    var body: some View {
        let winner = hidden ? nil : match.winner
        let lost = winner != nil && winner?.team.id != side.team.id
        HStack(spacing: 10) {
            Logo(url: side.team.logo, size: 28).opacity(lost ? 0.75 : 1)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    name(bold: winner != nil && !lost)
                    if !hidden, match.round == .league {
                        Text(side.record).font(.footnote).monospacedDigit().foregroundStyle(.tertiary).fixedSize()
                    }
                }
                name(bold: winner != nil && !lost)
            }
            Spacer(minLength: 0)
            if hidden {
                Text("–").font(.title3).foregroundStyle(.tertiary)
            } else if match.state != "pre", let score = side.score {
                HStack(spacing: 4) {
                    if match.onPenalties, let kicks = side.shootout {
                        Text("(\(kicks))").font(.footnote).monospacedDigit().foregroundStyle(.secondary)
                    }
                    Text("\(score)")
                        .font(.title3.weight(lost ? .regular : .bold))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                }
            }
        }
        .foregroundStyle(lost ? .secondary : .primary)
    }

    private func name(bold: Bool) -> some View {
        HStack(spacing: 5) {
            Text(side.team.shortName ?? side.team.name)
                .font(.body.weight(bold ? .semibold : .regular))
                .lineLimit(1)
            if model.isFavorite(team: side.team.id) {
                Image(systemName: "star.fill").font(.system(size: 10)).foregroundStyle(.yellow)
            }
        }
    }
}
