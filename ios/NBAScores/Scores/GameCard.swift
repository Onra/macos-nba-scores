import NBAKit
import SwiftUI

/// A game of the day: the two teams on the left, and on the right its status with what goes with it
/// (the TV network, the French channel that shows it live and the betting line before tip-off, the recap
/// once it is over).
struct GameCard: View {
    let game: Game
    @Environment(AppModel.self) private var model
    @Environment(\.pane) private var pane

    private static let sideWidth: CGFloat = 80

    /// In no-spoiler mode, the result stays hidden until it is asked for on the game's page.
    private var hidden: Bool { model.spoils(game) }

    var body: some View {
        PaneLink(value: Route.game(game.id)) {
            VStack(alignment: .leading, spacing: 8) {
                marks
                HStack(spacing: 12) {
                    VStack(spacing: 8) {
                        TeamRow(game: game, side: game.away, hidden: hidden)
                        TeamRow(game: game, side: game.home, hidden: hidden)
                    }
                    Rectangle().fill(.separator).frame(width: 1).padding(.vertical, 2)
                    side.frame(width: GameCard.sideWidth)
                }
            }
            .padding(.vertical, 12)
            .padding(.horizontal, 14)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .background(Theme.card, in: .rect(cornerRadius: Theme.cardRadius))
        // In the first of two panes, the game the second one shows is marked.
        .overlay {
            if pane?.selected == .game(game.id) {
                RoundedRectangle(cornerRadius: Theme.cardRadius).strokeBorder(.tint, lineWidth: 2)
            }
        }
        // Above the link, so that a tap on it does not open the game.
        .overlay(alignment: .bottomTrailing) {
            if let recap = game.recapURL {
                RecapButton(busy: model.openingRecap == game.id) {
                    Task {
                        await model.openRecap(game: game.id, date: game.date, away: game.away.team.nick,
                                              home: game.home.team.nick, video: recap)
                    }
                }
                    .frame(width: GameCard.sideWidth)
                    .padding(.trailing, 14)
                    .padding(.bottom, 12)
            }
        }
    }

    /// Above the teams: the note of the game, and what makes a game to come stand out. A game that can be
    /// watched live at a decent hour here is marked first, in green; then why it is worth a look.
    @ViewBuilder private var marks: some View {
        let live = Tonight.decentHour(game)
        let reasons = Tonight.reasons(game)
        if live || !reasons.isEmpty {
            HStack(spacing: 6) {
                note
                if live { GameMark(text: "Early tip-off", symbol: "clock", color: .green) }
                ForEach(reasons, id: \.self) { GameMark(text: $0, symbol: nil, color: .accentColor) }
                Spacer(minLength: 0)
            }
        } else {
            note
        }
    }

    /// The Cup round, the state of the series, or a note such as "Paris Game".
    @ViewBuilder private var note: some View {
        let cup = game.cup.map { $0 == .group || $0 == .other ? (model.cupGroup(of: game) ?? "NBA Cup") : "NBA Cup · \($0.rawValue)" }
        let text = cup ?? game.note
        if !text.isEmpty {
            HStack(spacing: 4) {
                if game.cup != nil { Image(systemName: "trophy.fill").font(.system(size: 9)) }
                Text(text).lineLimit(1)
            }
            .font(.caption.weight(.medium))
            .foregroundStyle(.secondary)
        }
    }

    private var side: some View {
        VStack(spacing: 4) {
            GameStatus(game: game, hidden: hidden)
            if game.recapURL != nil {
                // The room of the recap button, which sits above the link.
                RecapButton {}.hidden()
            } else {
                if !game.network.isEmpty, game.state != .post {
                    Text(game.network).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                }
                FrenchChannel(game: game, sport: .nba)
                if game.state == .pre, !game.odds.isEmpty {
                    Text(game.odds).font(.caption2).monospacedDigit().foregroundStyle(.tertiary).lineLimit(1)
                }
            }
        }
        .minimumScaleFactor(0.8)
        .frenchGuide(for: game)
    }
}

struct RecapButton: View {
    /// The recap is being looked for.
    var busy = false
    var hint = "Opens the game in the NBA app, or the recap video on NBA.com"
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label("Recap", systemImage: "play.fill")
                .font(.caption.weight(.semibold))
                .opacity(busy ? 0 : 1)
                .overlay { if busy { ProgressView().controlSize(.mini) } }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(.tint.opacity(0.14), in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .foregroundStyle(.tint)
        .disabled(busy)
        .accessibilityHint(hint)
    }
}

/// The tip-off time, the live clock in red, or the final line.
struct GameStatus: View {
    let game: Game
    var font = Font.subheadline
    /// The result is kept from the reader: no clock, and no word of an overtime.
    var hidden = false

    var body: some View {
        if hidden {
            HStack(spacing: 5) {
                if game.state == .live { Circle().fill(Theme.live).frame(width: 6, height: 6) }
                Text(game.state == .live ? "Live" : "Final")
                    .font(font.weight(game.state == .live ? .bold : .medium))
                    .foregroundStyle(game.state == .live ? AnyShapeStyle(Theme.live) : AnyShapeStyle(.secondary))
            }
        } else {
            shown
        }
    }

    @ViewBuilder private var shown: some View {
        switch (game.state, game.status) {
        case (_, .tipoff(let date)):
            Text(date.formatted(date: .omitted, time: .shortened))
                .font(font.weight(.semibold))
                .monospacedDigit()
        case (.live, .text(let text)):
            HStack(spacing: 5) {
                Circle().fill(Theme.live).frame(width: 6, height: 6)
                Text(text).font(font.weight(.bold)).monospacedDigit().foregroundStyle(Theme.live)
            }
            .lineLimit(1)
        case (_, .text(let text)):
            Text(text).font(font.weight(.medium)).foregroundStyle(.secondary).lineLimit(1)
        }
    }
}

struct TeamRow: View {
    let game: Game
    let side: Side
    /// The result is kept from the reader: no score, no record, and neither team set apart.
    var hidden = false
    /// A symbol after the name: the ball, for the team that has it.
    var marker: String?
    @Environment(AppModel.self) private var model

    var body: some View {
        let lost = !hidden && game.lost(side)
        HStack(spacing: 10) {
            Logo(side.team, size: 28).opacity(lost ? 0.75 : 1)
            // The record goes when the name needs its room.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    name(lost: lost)
                    // The record would say who won.
                    if !hidden {
                        Text(side.record).font(.footnote).monospacedDigit().foregroundStyle(.tertiary).fixedSize()
                    }
                }
                name(lost: lost)
            }
            Spacer(minLength: 0)
            if hidden {
                Text("–").font(.title3).foregroundStyle(.tertiary)
            } else if game.state != .pre, let score = side.score {
                Text("\(score)")
                    .font(.title3.weight(lost ? .regular : .bold))
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }
        }
        .foregroundStyle(lost ? .secondary : .primary)
    }

    private func name(lost: Bool) -> some View {
        HStack(spacing: 5) {
            // A college team's rank in the poll, or its seed.
            if let rank = side.rank {
                Text("\(rank)").font(.caption.weight(.semibold)).monospacedDigit().foregroundStyle(.secondary)
            }
            Text(side.team.name)
                .font(.body.weight(game.state == .post && !lost && !hidden ? .semibold : .regular))
                .lineLimit(1)
            if model.isFavorite(team: side.team.id) {
                Image(systemName: "star.fill").font(.system(size: 10)).foregroundStyle(.yellow)
            }
            if let marker {
                Image(systemName: marker).font(.system(size: 10)).foregroundStyle(.secondary)
            }
        }
    }
}

/// A small label on a game's card: "Watch live", "Top teams".
struct GameMark: View {
    let text: String
    let symbol: String?
    let color: Color

    var body: some View {
        HStack(spacing: 3) {
            if let symbol { Image(systemName: symbol).font(.system(size: 9, weight: .bold)) }
            Text(text)
        }
        .font(.caption2.weight(.bold))
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(color.opacity(0.15), in: .capsule)
        .foregroundStyle(color)
        .lineLimit(1)
        .fixedSize()
    }
}
