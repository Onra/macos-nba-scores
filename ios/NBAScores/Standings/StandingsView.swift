import NBAKit
import SwiftUI

/// The tables of a season. The regular season is here; the NBA Cup and the playoffs come later.
struct StandingsView: View {
    @Environment(AppModel.self) private var model
    @State private var table = Kind.season
    /// The season picked in the menu, once one is; until then, the latest.
    @State private var picked: Int?

    enum Kind: String, CaseIterable {
        case season = "Season"
        case cup = "NBA Cup"
        case playoffs = "Playoffs"
    }

    static let columns = ["W-L", "PCT", "GB", "HOME", "AWAY", "L10", "STRK"]
    static let widths: [CGFloat] = [50, 50, 40, 54, 54, 46, 48]

    private var season: Int { picked ?? model.latestSeason }

    var body: some View {
        let season = season
        ScrollView {
            VStack(spacing: 18) {
                Picker("Table", selection: $table) {
                    ForEach(Kind.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                switch table {
                case .season:
                    if let standings = model.standings[season] {
                        // East first, then West.
                        ForEach(standings.conferences.sorted { $0.name < $1.name }) { conference in
                            self.conference(conference, standings: standings, season: season)
                        }
                        if standings.played { legend(season) }
                    } else {
                        LoadingView(failed: model.failedStandings.contains(season)) {
                            await model.fetchStandings(season, force: true)
                        }
                    }
                case .cup, .playoffs:
                    ContentUnavailableView {
                        Label(table == .cup ? "NBA Cup" : "Playoffs", systemImage: "trophy")
                    } description: {
                        Text("The groups and the bracket arrive in a coming version.")
                    }
                    .padding(.top, 40)
                }
            }
            .padding(.horizontal, Theme.margin)
            .padding(.bottom, 24)
        }
        .background(Theme.page)
        .navigationTitle("Standings")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { seasonMenu }
        }
        .refreshable { await model.fetchStandings(season, force: true) }
        .task(id: season) { await model.fetchStandings(season) }
    }

    /// Every season back to 2002-03, the first one ESPN has standings for.
    private var seasonMenu: some View {
        let latest = model.latestSeason
        return Menu {
            if latest >= Standings.firstSeason {
                Picker("Season", selection: Binding(get: { season }, set: { picked = $0 })) {
                    ForEach(Array(stride(from: latest, through: Standings.firstSeason, by: -1)), id: \.self) { year in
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
