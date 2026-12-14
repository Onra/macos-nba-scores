import NBAKit
import SwiftUI

/// On top of today's scores, the games to come that are worth a look, side by side, the most first:
/// why each stands out, who scores for each team, and which of them are hurt.
struct TonightStrip: View {
    let picks: [TonightPick]
    /// Every game to come today.
    let games: [Game]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Image(systemName: "sparkles").foregroundStyle(.tint)
                Text("Tonight")
                Spacer()
                Text(summary).font(.caption.weight(.regular)).monospacedDigit().foregroundStyle(.secondary)
            }
            .font(.subheadline.weight(.bold))
            .padding(.horizontal, Theme.margin + 4)
            ScrollView(.horizontal) {
                LazyHStack(spacing: 10) {
                    ForEach(picks) { pick in
                        PaneLink(value: Route.game(pick.id)) { TonightCard(pick: pick) }.buttonStyle(.plain)
                    }
                }
                .scrollTargetLayout()
                .padding(.horizontal, Theme.margin)
            }
            .scrollIndicators(.hidden)
            .scrollTargetBehavior(.viewAligned)
        }
    }

    /// "11 games · from 1:00"
    private var summary: String {
        let count = games.count == 1 ? "1 game" : "\(games.count) games"
        guard let first = games.map(\.date).min() else { return count }
        return "\(count) · from \(first.formatted(date: .omitted, time: .shortened))"
    }
}

/// A game to come that is worth a look.
struct TonightCard: View {
    let pick: TonightPick
    @Environment(AppModel.self) private var model
    @Environment(\.pane) private var pane

    var body: some View {
        let game = pick.game
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(game.date.formatted(date: .omitted, time: .shortened)).font(.subheadline.weight(.bold)).monospacedDigit()
                ForEach(pick.reasons.prefix(2), id: \.self) { reason in
                    Text(reason)
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(.tint.opacity(0.15), in: .capsule)
                        .foregroundStyle(.tint)
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 8) {
                side(game.away)
                Text("@").font(.caption).foregroundStyle(.tertiary)
                side(game.home)
                Spacer(minLength: 0)
            }
            VStack(alignment: .leading, spacing: 2) {
                // Each team's best scorer of the season.
                Text([game.away, game.home].filter { !$0.scorer.isEmpty }.map { "\($0.scorer) \($0.scorerPoints)" }.joined(separator: " · "))
                    .foregroundStyle(.secondary)
                let doubts = model.doubts(game)
                if !doubts.isEmpty {
                    Text(doubts.prefix(2).map { "\($0.name) \($0.status.lowercased())" }.joined(separator: " · "))
                        .fontWeight(.semibold)
                        .foregroundStyle(doubts.contains { $0.status == "Out" } ? .red : .orange)
                }
            }
            .font(.caption)
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.85)
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(width: 272, height: 110, alignment: .topLeading)
        .background(Theme.card, in: .rect(cornerRadius: Theme.cardRadius))
        // In the first of two panes, the game the second one shows is marked.
        .overlay {
            if pane?.selected == .game(game.id) {
                RoundedRectangle(cornerRadius: Theme.cardRadius).strokeBorder(.tint, lineWidth: 2)
            }
        }
    }

    private func side(_ side: Side) -> some View {
        HStack(spacing: 5) {
            Logo(side.team, size: 26)
            Text(side.team.abbr).font(.subheadline.weight(.semibold))
            Text(side.record).font(.caption2).monospacedDigit().foregroundStyle(.secondary)
        }
    }
}
