import NBAKit
import SwiftUI

/// The NBA Cup of a season: the knockout tree and the six group tables.
struct CupView: View {
    let cup: CupData
    @Environment(AppModel.self) private var model

    static let columns = ["W-L", "DIFF", "PF", "PA", "GB"]
    static let widths: [CGFloat] = [44, 48, 44, 44, 34]

    var body: some View {
        if !cup.hasGames {
            ContentUnavailableView("No NBA Cup games yet", systemImage: "trophy")
                .padding(.top, 40)
        } else {
            // The knockout tree: under the groups while they are played, on top once the quarterfinals are set.
            VStack(spacing: 22) {
                if cup.bracket.set { tree }
                groups
                if !cup.bracket.set { tree }
            }
        }
    }

    private var tree: some View {
        VStack(spacing: 12) {
            SectionTitle(cup.bracket.projected && !cup.bracket.set ? "Knockout rounds · projected" : "Knockout rounds")
                .padding(.horizontal, Theme.margin)
            BracketView(rounds: rounds, champion: cup.bracket.champion.map { BracketChampion(name: $0.name, logo: $0.logo) })
        }
    }

    private var rounds: [BracketRound] {
        let bracket = cup.bracket
        return [
            BracketRound(title: "Quarterfinals", nodes: (bracket.west.quarterfinals + bracket.east.quarterfinals).enumerated().map { node($1, "qf\($0)") }),
            BracketRound(title: "Semifinals", nodes: [node(bracket.west.semifinal, "sf0"), node(bracket.east.semifinal, "sf1")]),
            BracketRound(title: "Final", nodes: [node(bracket.final, "final")]),
        ]
    }

    private func node(_ game: CupCard, _ place: String) -> BracketNode {
        func line(_ side: CupSide, other: CupSide) -> BracketLine {
            BracketLine(seed: side.seed, name: side.nick.isEmpty ? "TBD" : side.name, logo: side.logo,
                        figure: game.state == .pre ? "" : side.score,
                        bold: side.winner, dimmed: other.winner, projected: side.projected)
        }
        return BracketNode(id: place, top: line(game.top, other: game.bottom), bottom: line(game.bottom, other: game.top),
                           footer: when(game), live: game.state == .live,
                           route: game.id.isEmpty ? nil : .game(game.id))
    }

    /// When the game is played, or how it ended. A game whose teams are not known has a day but no hour yet.
    private func when(_ game: CupCard) -> String {
        if game.day.isEmpty { return "" }
        let known = !game.top.nick.isEmpty && !game.bottom.nick.isEmpty && !game.top.projected && !game.bottom.projected
        if game.state == .pre, !known { return GameDay.label(game.day) }
        return gameWhen(day: game.day, date: game.date, state: game.state, detail: game.detail)
    }

    private var groups: some View {
        VStack(spacing: 14) {
            ForEach(cup.groups.sorted { ($0.conf == "West" ? 0 : 1, $0.name) < ($1.conf == "West" ? 0 : 1, $1.name) }) { group in
                table(group)
            }
        }
        .padding(.horizontal, Theme.margin)
    }

    private func table(_ group: CupGroup) -> some View {
        let season = Season.endYear(cup.season)
        let rows: [StatRow<CupRow>] = [.header(group.name)] + group.teams.map { team in
            StatRow(id: team.id, item: team,
                    cells: [StatCell(team.record, bold: true), StatCell(team.diff), StatCell("\(team.pointsFor)"),
                            StatCell("\(team.pointsAgainst)"), StatCell(team.gamesBehind)],
                    route: team.teamID.isEmpty ? nil : .team(team.teamID, season),
                    // The group winner goes through.
                    cut: group.started && team.rank == 1 ? .green : nil)
        }
        return StatTable(columns: CupView.columns, widths: CupView.widths, leadWidth: 168, rowHeight: 44, rows: rows) { team in
            HStack(spacing: 7) {
                Text(group.started ? "\(team.rank)" : "")
                    .font(.footnote).monospacedDigit().foregroundStyle(.secondary)
                    .frame(width: 12, alignment: .trailing)
                Logo(url: team.logo, size: 24)
                VStack(alignment: .leading, spacing: 0) {
                    Text(team.name).font(.subheadline.weight(.medium))
                    // A place in the knockout rounds, settled or held for now.
                    if !team.tag.isEmpty {
                        Text(team.tag).font(.caption2.weight(.semibold)).foregroundStyle(.tint)
                    }
                }
            }
            .opacity(team.eliminated ? 0.5 : 1)
        }
        .padding(.vertical, 6)
        .background(Theme.card, in: .rect(cornerRadius: Theme.cardRadius))
        .clipShape(.rect(cornerRadius: Theme.cardRadius))
    }
}

/// The NBA Cup or the playoffs of a season, opened from a title on a card.
struct BracketPage: View {
    let key: TableKey
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            TableContent(key: key).padding(.top, 8).padding(.bottom, 24)
        }
        .background(Theme.page)
        .navigationTitle("\(Season.label(key.season)) \(key.table.rawValue)")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await model.fetch(key, force: true) }
        .task(id: key) { await model.fetch(key) }
    }
}

/// The Cup or the playoffs of a season, once loaded. The first time a past season is asked for, every
/// day of it is fetched, which takes a few seconds.
struct TableContent: View {
    let key: TableKey
    @Environment(AppModel.self) private var model

    var body: some View {
        if key.table == .cup, let cup = model.cups[key.season] {
            CupView(cup: cup)
        } else if key.table == .playoffs, let bracket = model.brackets[key.season] {
            PlayoffsView(bracket: bracket)
        } else {
            LoadingView(failed: model.failedTables.contains(key)) { await model.fetch(key, force: true) }
        }
    }
}
