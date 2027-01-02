import NBAKit
import SwiftUI

/// The Cup or the playoffs of a season: the groups and the play-in in tables, the knockout rounds as a bracket.
struct TVBracketPage: View {
    let key: TableKey
    /// Under the tables' own top, which already says the season and scrolls the page.
    var embedded = false
    @Environment(AppModel.self) private var model

    var body: some View {
        if embedded {
            content
        } else {
            TVPage {
                TVHeading("\(Season.label(key.season)) \(key.table.rawValue)")
                content
            }
            .task(id: key) { await model.fetch(key) }
        }
    }

    @ViewBuilder private var content: some View {
        switch key.table {
        case .cup:
            if let cup = model.cups[key.season] { self.cup(cup) } else { loading }
        default:
            if let bracket = model.brackets[key.season] { playoffs(bracket) } else { loading }
        }
    }

    private var loading: some View {
        TVLoading(failed: model.failedTables.contains(key)) { await model.fetch(key, force: true) }
    }

    private func name(_ id: String, _ abbr: String) -> String { model.teams[id]?.shortName ?? abbr }

    // MARK: Playoffs

    @ViewBuilder private func playoffs(_ bracket: PlayoffBracket) -> some View {
        if bracket.projected || bracket.phase == .upcoming {
            Text(bracket.phase == .upcoming ? "The playoffs have not started." : "Projected from the standings as they are today.")
                .font(.callout).foregroundStyle(.secondary).tvMargins()
        }
        TVBracket(rounds: [
            TVBracketRound(title: "First round", nodes: (bracket.west.round1 + bracket.east.round1).map(node)),
            TVBracketRound(title: "Conference semifinals", nodes: (bracket.west.round2 + bracket.east.round2).map(node)),
            TVBracketRound(title: "Conference finals", nodes: [bracket.west.finals, bracket.east.finals].map(node)),
            TVBracketRound(title: "NBA Finals", nodes: [node(bracket.finals)]),
        ], champion: bracket.champion.map { (name($0.id, $0.abbr), $0.logo) })
        if bracket.west.hasPlayIn || bracket.east.hasPlayIn {
            HStack(alignment: .top, spacing: TVLayout.gap) {
                playIn("West play-in", bracket.west.playIn)
                playIn("East play-in", bracket.east.playIn)
            }
            .tvMargins()
        }
    }

    private func node(_ series: SeriesCard) -> TVBracketNode {
        func line(_ side: SeriesSide) -> TVBracketLine {
            TVBracketLine(seed: side.seed, name: side.id.isEmpty ? "" : name(side.id, side.abbr), logo: side.logo,
                          figure: series.games.isEmpty ? "" : "\(side.wins)", bold: side.winner,
                          dimmed: series.state == .post && !side.winner)
        }
        return TVBracketNode(id: series.id, top: line(series.top), bottom: line(series.bottom), footer: series.label,
                             live: series.state == .live, projected: series.top.projected || series.bottom.projected,
                             route: series.games.isEmpty ? nil : .series(series))
    }

    private func playIn(_ title: String, _ slots: [PlayInSlot]) -> some View {
        TVTable(title: title, lead: "Game", columns: ["Score"],
                lines: slots.compactMap { slot in
                    guard let game = slot.game else { return nil }
                    return TVLine(id: slot.id, title: "\(game.away.abbr) @ \(game.home.abbr)", subtitle: slot.label,
                                  values: [game.state == .pre ? game.detail : "\(game.away.score)-\(game.home.score)"], route: .game(game.id))
                },
                columnWidth: 260)
    }

    // MARK: The Cup

    @ViewBuilder private func cup(_ cup: CupData) -> some View {
        if cup.bracket.set {
            let bracket = cup.bracket
            TVBracket(rounds: [
                TVBracketRound(title: "Quarterfinals", nodes: (bracket.west.quarterfinals + bracket.east.quarterfinals).enumerated().map { node($1, "qf\($0)") }),
                TVBracketRound(title: "Semifinals", nodes: [node(bracket.west.semifinal, "sfw"), node(bracket.east.semifinal, "sfe")]),
                TVBracketRound(title: "Final", nodes: [node(bracket.final, "final")]),
            ], champion: bracket.champion.map { (name($0.teamID, $0.abbr), $0.logo) })
        }
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: TVLayout.gap, alignment: .top), count: 3), spacing: TVLayout.gap) {
            ForEach(cup.groups) { group in
                TVTable(title: group.name, lead: "Team", columns: ["W-L", "Diff"],
                        lines: group.teams.map { row in
                            TVLine(id: row.id, rank: "\(row.rank)", mark: .logo(row.logo), title: row.nick, subtitle: row.tag,
                                   values: [row.record, row.diff], strong: [0], dim: row.eliminated,
                                   route: row.teamID.isEmpty ? nil : .team(row.teamID, 0))
                        },
                        columnWidth: 90)
            }
        }
        .tvMargins()
    }

    private func node(_ card: CupCard, _ id: String) -> TVBracketNode {
        func line(_ side: CupSide) -> TVBracketLine {
            TVBracketLine(seed: side.seed, name: side.teamID.isEmpty ? (side.name == "TBD" ? "" : side.name) : name(side.teamID, side.abbr),
                          logo: side.logo, figure: side.score, bold: side.winner, dimmed: card.state == .post && !side.winner)
        }
        return TVBracketNode(id: card.id.isEmpty ? id : card.id, top: line(card.top), bottom: line(card.bottom), footer: card.detail,
                             live: card.state == .live, projected: card.top.projected || card.bottom.projected,
                             route: card.id.isEmpty ? nil : .game(card.id))
    }
}

/// A playoff series: how it stands, and its games.
struct TVSeriesPage: View {
    let series: SeriesCard
    @Environment(AppModel.self) private var model

    var body: some View {
        TVPage {
            HStack(spacing: 60) {
                side(series.top)
                Text("\(series.top.wins) – \(series.bottom.wins)").font(.system(size: 110, weight: .bold)).monospacedDigit()
                side(series.bottom)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 30)
            .focusSection()
            TVTable(title: series.label, lead: "Game", columns: ["Score"],
                    lines: series.games.map { game in
                        let hidden = model.spoils(game.id, date: game.tipoff, state: game.state)
                        return TVLine(id: game.id, title: "Game \(game.number) · \(game.away.abbr) @ \(game.home.abbr)",
                                      subtitle: game.tipoff.map { $0.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute()) } ?? "",
                                      values: [game.state == .pre ? "" : hidden ? "–" : "\(game.away.score)-\(game.home.score)"], route: .game(game.id))
                    },
                    columnWidth: 260)
                .tvMargins()
        }
    }

    private func side(_ side: SeriesSide) -> some View {
        NavigationLink(value: Route.team(side.id, 0)) {
            VStack(spacing: 10) {
                Logo(url: side.logo, size: 150)
                Text(model.teams[side.id]?.shortName ?? side.abbr).font(.headline)
                if side.seed > 0 { Text("Seed \(side.seed)").font(.caption).foregroundStyle(.secondary) }
            }
            .padding(24)
            .frame(width: 340, height: 300)
        }
        .buttonStyle(.card)
        .disabled(side.id.isEmpty)
    }
}

/// The voting of an award in a season.
struct TVAwardPage: View {
    let key: AwardKey
    @Environment(AppModel.self) private var model
    @State private var picked: Int?

    private var shown: AwardKey { AwardKey(kind: key.kind, season: picked ?? key.season, me: key.me) }

    var body: some View {
        let shown = shown
        let page = model.awards[shown] ?? model.awards[AwardKey(kind: shown.kind, season: shown.season)]
        TVPage {
            TVHeading(title: key.kind.title, subtitle: Season.label(shown.season)) {
                Menu {
                    Picker("Season", selection: Binding(get: { shown.season }, set: { picked = $0 })) {
                        ForEach(Array(stride(from: Awards.lastSeason(), through: key.kind.firstSeason, by: -1)), id: \.self) { year in
                            Text(Season.label(year)).tag(year)
                        }
                    }
                } label: {
                    Label(Season.label(shown.season), systemImage: "calendar")
                }
            }
            .focusSection()
            if let page {
                let groups = Dictionary(grouping: page.rows, by: \.group)
                ForEach(page.rows.map(\.group).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }, id: \.self) { group in
                    TVTable(title: group, lead: key.kind == .coy ? "Coach" : "Player", columns: ["First", "Points", "Share"],
                            lines: (groups[group] ?? []).map { vote in
                                TVLine(id: vote.id, rank: vote.rank, mark: .logo(model.teams[vote.teamID]?.logo), title: vote.name,
                                       subtitle: [vote.team, vote.pos].filter { !$0.isEmpty }.joined(separator: " · "),
                                       values: [vote.first, vote.points, vote.shareText],
                                       strong: vote.athlete == key.me && !key.me.isEmpty ? [0, 1, 2] : [2],
                                       route: !vote.athlete.isEmpty ? .player(vote.athlete) : !vote.coach.isEmpty ? .coach(vote.coach) : nil)
                            },
                            columnWidth: 160)
                        .tvMargins()
                }
            } else {
                TVLoading(failed: model.failedAwards.contains(shown)) { await model.fetchAward(shown) }
            }
        }
        .task(id: shown) { await model.fetchAward(shown) }
    }
}
