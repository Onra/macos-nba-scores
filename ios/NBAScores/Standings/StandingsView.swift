import NBAKit
import SwiftUI

/// The tables of a season: the regular season, the NBA Cup and the playoffs.
struct StandingsView: View {
    @Environment(AppModel.self) private var model

    static let columns = ["W-L", "PCT", "GB", "HOME", "AWAY", "L10", "STRK"]
    static let widths: [CGFloat] = [50, 50, 40, 54, 54, 46, 48]

    /// The playoffs during the play-in and the playoffs, the regular season the rest of the year.
    private var table: Table { model.standingsTable ?? (model.seasonType == 3 || model.seasonType == 5 ? .playoffs : .season) }

    /// The latest season a table has: this one's Cup and playoffs show before they start, as they stand.
    private func latest(_ table: Table) -> Int { table == .season || table == .players ? model.latestSeason : model.seasonYear }

    /// The season picked, within what the table has.
    private var season: Int {
        let latest = latest(table)
        return min(max(model.standingsSeason ?? latest, table.firstSeason), max(latest, table.firstSeason))
    }

    var body: some View {
        let table = table, season = season
        let key = TableKey(table: table, season: season)
        ScrollView {
            VStack(spacing: 18) {
                Picker("Table", selection: Binding(get: { table }, set: { model.standingsTable = $0 })) {
                    ForEach(Table.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .padding(.horizontal, Theme.margin)
                if model.latestSeason == 0 {
                    LoadingView(failed: !model.failedDays.isEmpty) { await model.fetchCurrent() }
                } else if table == .season {
                    Columns(minWidth: 520) {
                        if let standings = model.standings[season] {
                            // East first, then West.
                            ForEach(standings.conferences.sorted { $0.name < $1.name }) { conference in
                                self.conference(conference, standings: standings, season: season)
                            }
                            if standings.played { legend(season).fullRow() }
                        } else {
                            LoadingView(failed: model.failedTables.contains(key)) { await model.fetch(key, force: true) }.fullRow()
                        }
                    }
                    .padding(.horizontal, Theme.margin)
                } else if table == .players {
                    LeadersView(season: season)
                } else {
                    TableContent(key: key)
                }
            }
            .padding(.bottom, 24)
        }
        .background(Theme.page)
        .navigationTitle("Standings")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { seasonMenu }
            #if !os(tvOS)
            ToolbarSpacer(.fixed, placement: .topBarTrailing)
            #endif
            ToolbarItem(placement: .topBarTrailing) { SportMenu() }
        }
        .refreshable { await model.fetch(key, force: true) }
        .task(id: key) { await model.fetch(key) }
    }

    /// Every season the table has: the standings since 2002-03, the Cup since 2023-24, the playoffs since 2007-08.
    private var seasonMenu: some View {
        let table = table, season = season
        let latest = latest(table)
        return Menu {
            if latest >= table.firstSeason {
                Picker("Season", selection: Binding(get: { season }, set: { model.standingsSeason = $0 })) {
                    ForEach(Array(stride(from: latest, through: table.firstSeason, by: -1)), id: \.self) { year in
                        Text(Season.label(year)).tag(year)
                    }
                }
            }
        } label: {
            Text(season > 0 ? Season.label(season) : "Season").font(.subheadline.weight(.semibold)).monospacedDigit()
        }
    }

    private func conference(_ conference: Conference, standings: Standings, season: Int) -> some View {
        let cuts = StandingsView.cuts(season)
        let rows: [StatRow<Standing>] = [.header(conference.name.replacingOccurrences(of: " Conference", with: ""))]
            + conference.teams.map { standing in
                StatRow(id: standing.id, item: standing,
                        cells: [StatCell(standing.record, bold: true), StatCell(standing.pct), StatCell(standing.gamesBehind),
                                StatCell(standing.home), StatCell(standing.road), StatCell(standing.lastTen),
                                StatCell(standing.streak)],
                        route: standing.team.id.isEmpty ? nil : .team(standing.team.id, season),
                        cut: standings.played ? cuts[standing.seed] : nil)
            }
        return StatTable(columns: StandingsView.columns, widths: StandingsView.widths, leadWidth: 168, rowHeight: 42, rows: rows) { standing in
            HStack(spacing: 8) {
                Text(standing.seed > 0 ? "\(standing.seed)" : "")
                    .font(.footnote)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(width: 18, alignment: .trailing)
                Logo(standing.team, size: 26)
                Text(standing.team.name).font(.subheadline.weight(.medium))
            }
        }
        .padding(.vertical, 6)
        .background(Theme.card, in: .rect(cornerRadius: Theme.cardRadius))
        .clipShape(.rect(cornerRadius: Theme.cardRadius))
    }

    /// The lines of a table, by the seed they run under: the playoffs under the 6th and the play-in under
    /// the 10th since 2020-21, the playoffs under the 8th before.
    static func cuts(_ season: Int) -> [Int: Color] {
        season >= 2021 ? [6: .green, 10: .orange] : [8: .green]
    }

    private func legend(_ season: Int) -> some View {
        HStack(spacing: 14) {
            mark(.green, "Playoffs")
            if season >= 2021 { mark(.orange, "Play-in") }
            Spacer()
        }
        .padding(.horizontal, 4)
    }

    private func mark(_ color: Color, _ label: String) -> some View {
        HStack(spacing: 6) {
            Capsule().fill(color).frame(width: 14, height: 3)
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
    }
}
