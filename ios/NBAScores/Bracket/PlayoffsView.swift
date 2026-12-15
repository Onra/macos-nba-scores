import NBAKit
import SwiftUI

/// The playoffs of a season: the tree of series, round by round, and the play-in.
struct PlayoffsView: View {
    let bracket: PlayoffBracket
    @Environment(AppModel.self) private var model

    var body: some View {
        let playIn = bracket.west.hasPlayIn || bracket.east.hasPlayIn
        VStack(spacing: 20) {
            // While the play-in is played, it comes first.
            if playIn, bracket.phase == .playIn { self.playIn }
            VStack(spacing: 8) {
                BracketView(rounds: rounds, champion: bracket.champion.map {
                    BracketChampion(name: model.teams[$0.id]?.shortName ?? $0.abbr, logo: $0.logo)
                })
                if bracket.phase != .done, bracket.phase != .playoffs {
                    Text(bracket.phase.rawValue.prefix(1).uppercased() + bracket.phase.rawValue.dropFirst())
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, Theme.margin + 4)
                }
            }
            if playIn, bracket.phase != .playIn { self.playIn }
            PlayoffRules.nba(season: Season.endYear(bracket.season))
        }
    }

    private var rounds: [BracketRound] {
        func round(_ title: String, _ series: [SeriesCard]) -> BracketRound {
            BracketRound(title: title, nodes: series.enumerated().map { node($1, place: "\(title):\($0)") })
        }
        return [
            round("1st round", bracket.west.round1 + bracket.east.round1),
            round("Semis", bracket.west.round2 + bracket.east.round2),
            round("Conf. finals", [bracket.west.finals, bracket.east.finals]),
            round("Finals", [bracket.finals]),
        ]
    }

    /// `place`: where the series is in the tree, which tells apart the ones whose teams are not known yet.
    private func node(_ series: SeriesCard, place: String) -> BracketNode {
        func line(_ side: SeriesSide, other: SeriesSide) -> BracketLine {
            BracketLine(seed: side.seed, name: side.id.isEmpty ? side.abbr : model.teams[side.id]?.shortName ?? side.abbr,
                        logo: side.logo, figure: series.state == .pre ? "" : "\(side.wins)",
                        bold: side.winner, dimmed: other.winner, projected: side.projected)
        }
        return BracketNode(id: place, top: line(series.top, other: series.bottom), bottom: line(series.bottom, other: series.top),
                           footer: PlayoffsView.footer(series), live: series.state == .live,
                           route: series.games.isEmpty ? nil : .series(series))
    }

    /// Under a series: the game being played, the next one, or nothing once it is over.
    static func footer(_ series: SeriesCard) -> String {
        guard let next = series.games.first(where: { $0.state != .post }) else { return "" }
        let name = next.number > 0 ? "Game \(next.number)" : "Next"
        if next.state == .live { return "\(name) · \(next.detail)" }
        return "\(name) · \(gameWhen(day: next.day, date: next.date, state: next.state, detail: next.detail))"
    }

    private var playIn: some View {
        VStack(spacing: 14) {
            ForEach([("West", bracket.west), ("East", bracket.east)], id: \.0) { name, conference in
                if conference.hasPlayIn {
                    VStack(spacing: 10) {
                        SectionTitle("Play-in · \(name)")
                        Rows(conference.playIn) { slot in
                            BracketGameRow(label: slot.label, game: slot.game)
                        }
                        .modifier(InsetCard())
                    }
                }
            }
        }
        .padding(.horizontal, Theme.margin)
    }
}

/// One play-in or series game: its name and when, and the result with the winner in bold.
struct BracketGameRow: View {
    let label: String
    let game: PlayoffGame?

    var body: some View {
        let row = HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(label).font(.subheadline.weight(.medium)).lineLimit(1)
                Text(game.map { gameWhen(day: $0.day, date: $0.date, state: $0.state, detail: $0.detail) } ?? "To be played")
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(game?.state == .live ? AnyShapeStyle(Theme.live) : AnyShapeStyle(.secondary))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            Spacer(minLength: 4)
            if let game {
                HStack(spacing: 6) {
                    Logo(url: game.away.logo, size: 22)
                    side(game.away, game: game, scoreFirst: false)
                    Text(game.state == .pre ? "at" : "–").foregroundStyle(.tertiary)
                    side(game.home, game: game, scoreFirst: true)
                    Logo(url: game.home.logo, size: 22)
                }
                .font(.subheadline)
                .monospacedDigit()
                .fixedSize()
                Image(systemName: "chevron.right").font(.caption2.weight(.bold)).foregroundStyle(.tertiary)
            }
        }
        .padding(.vertical, 9)
        .contentShape(.rect)
        if let game, !game.id.isEmpty {
            PaneLink(value: Route.game(game.id)) { row }.buttonStyle(.plain)
        } else {
            row
        }
    }

    private func side(_ team: BracketTeam, game: PlayoffGame, scoreFirst: Bool) -> some View {
        let score = game.state != .pre
        let lost = game.state == .post && !team.winner
        let parts = score ? (scoreFirst ? [team.score, team.abbr] : [team.abbr, team.score]) : [team.abbr]
        return Text(parts.joined(separator: " "))
            .fontWeight(score && !lost ? .bold : .regular)
            .foregroundStyle(lost ? .secondary : .primary)
    }
}

/// The games of one series, in order.
struct SeriesView: View {
    let series: SeriesCard
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                HStack(spacing: 0) {
                    team(series.top)
                    VStack(spacing: 4) {
                        Text("\(series.top.wins) – \(series.bottom.wins)")
                            .font(.system(size: 34, weight: .bold))
                            .monospacedDigit()
                        if series.state == .live {
                            Text("LIVE").font(.caption2.weight(.heavy)).foregroundStyle(.white)
                                .padding(.horizontal, 7).padding(.vertical, 2)
                                .background(Theme.live, in: .capsule)
                        }
                    }
                    .frame(minWidth: 110)
                    team(series.bottom)
                }
                .padding(.top, 8)
                Rows(Array(series.games.enumerated()).map { Numbered(index: $0.offset, game: $0.element) }) { item in
                    BracketGameRow(label: "Game \(item.game.number > 0 ? item.game.number : item.index + 1)", game: item.game)
                }
                .modifier(InsetCard())
            }
            .padding(.horizontal, Theme.margin)
            .padding(.bottom, 24)
        }
        .background(Theme.page)
        .navigationTitle(series.label.isEmpty ? "Series" : series.label)
        .navigationBarTitleDisplayMode(.inline)
    }

    private struct Numbered: Identifiable {
        let index: Int
        let game: PlayoffGame
        var id: String { game.id }
    }

    private func team(_ side: SeriesSide) -> some View {
        PaneLink(value: Route.team(side.id, 0)) {
            VStack(spacing: 5) {
                Logo(url: side.logo, size: 52)
                Text(model.teams[side.id]?.shortName ?? side.abbr)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                if side.seed > 0 {
                    Text("Seed \(side.seed)").font(.caption).foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(side.id.isEmpty)
    }
}
