import HoopsKit
import LeagueKit
import NBAKit
import SwiftUI

/// The tables of a WNBA season: the league as one table, which is what the playoffs go by, its two
/// conferences, the playoffs as a tree, and the players ranked on a figure.
struct WNBAStandingsView: View {
    @Environment(WNBAModel.self) private var wnba

    static let columns = ["W", "L", "PCT", "GB", "HOME", "AWAY", "CONF", "PF", "PA", "DIFF", "L10", "STRK"]
    static let widths: [CGFloat] = [34, 34, 48, 42, 58, 58, 58, 50, 50, 52, 52, 48]

    var body: some View {
        @Bindable var wnba = wnba
        let table = wnba.table
        ScrollView {
            VStack(spacing: 18) {
                Picker("Table", selection: $wnba.table) {
                    ForEach(WNBATable.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .padding(.horizontal, Theme.margin)
                switch table {
                case .players: HoopsLeadersView().environment(wnba as HoopsModel)
                case .playoffs: playoffs
                default:
                    Columns(minWidth: 600) {
                        if let standings = wnba.standings {
                            if table == .league { league(standings) } else { conferences(standings) }
                            legend(standings).fullRow()
                        } else {
                            LoadingView(failed: wnba.failedStandings) { await wnba.fetchStandings(force: true) }.fullRow()
                        }
                    }
                    .padding(.horizontal, Theme.margin)
                }
            }
            .padding(.bottom, 24)
        }
        .background(Theme.page)
        .navigationTitle("Standings")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Text(wnba.statsSeason > 0 ? String(wnba.statsSeason) : "").font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(.secondary)
            }
            #if !os(tvOS)
            ToolbarSpacer(.fixed, placement: .topBarTrailing)
            #endif
            ToolbarItem(placement: .topBarTrailing) { SportMenu() }
        }
        .refreshable { await load(table, force: true) }
        .task(id: table) { await load(table) }
    }

    private func load(_ table: WNBATable, force: Bool = false) async {
        switch table {
        case .players: await wnba.fetchLeaders(wnba.leaderStat, force: force)
        case .playoffs: await wnba.fetchPlayoffs(force: force)
        default: await wnba.fetchStandings(force: force)
        }
    }

    private func row(_ line: WNBAStanding, gamesBehind: String, cut: Color? = nil) -> StatRow<WNBAStanding> {
        StatRow(id: line.id, item: line,
                cells: [StatCell("\(line.wins)", bold: true), StatCell("\(line.losses)"), StatCell(line.pct), StatCell(gamesBehind),
                        StatCell(line.home), StatCell(line.road), StatCell(line.inConference), StatCell(line.pointsFor),
                        StatCell(line.pointsAgainst), StatCell(line.diff), StatCell(line.lastTen), StatCell(line.streak)],
                route: .wnba(.team(line.team.id)), cut: cut)
    }

    /// The league as one table, a line under the eighth: the last team the playoffs take.
    private func league(_ standings: WNBAStandings) -> some View {
        let first = standings.league.first
        return table([.header("WNBA")] + standings.league.map { line in
            row(line, gamesBehind: WNBAStandingsView.behind(line, first), cut: line.seed == WNBAStandings.playoffTeams ? .green : nil)
        }, ranked: true)
    }

    @ViewBuilder private func conferences(_ standings: WNBAStandings) -> some View {
        ForEach(standings.conferences) { conference in
            table([.header(conference.name)] + conference.teams.map { row($0, gamesBehind: $0.gamesBehind) }, ranked: false)
        }
    }

    /// The games a team is behind the first of the league: half the gap in wins and in losses.
    static func behind(_ line: WNBAStanding, _ first: WNBAStanding?) -> String {
        guard let first else { return "" }
        let gap = Double((first.wins - line.wins) + (line.losses - first.losses)) / 2
        return gap <= 0 ? "-" : gap == gap.rounded() ? "\(Int(gap))" : String(format: "%.1f", gap)
    }

    private func table(_ rows: [StatRow<WNBAStanding>], ranked: Bool) -> some View {
        StatTable(columns: WNBAStandingsView.columns, widths: WNBAStandingsView.widths, leadWidth: ranked ? 170 : 150, rowHeight: 42, rows: rows) { line in
            HStack(spacing: 8) {
                if ranked {
                    Text("\(line.seed)").font(.footnote).monospacedDigit().foregroundStyle(.secondary).frame(width: 18, alignment: .trailing)
                }
                Logo(url: line.team.logo, size: 26)
                Text(line.team.shortName ?? line.team.name).font(.subheadline.weight(.medium)).lineLimit(1)
                    .foregroundStyle(line.clincher == "e" ? .secondary : .primary)
                if !line.clincher.isEmpty, line.clincher != "e" {
                    Text(line.clincher).font(.caption2.weight(.bold)).foregroundStyle(.tint)
                }
            }
        }
        .padding(.vertical, 6)
        .background(Theme.card, in: .rect(cornerRadius: Theme.cardRadius))
        .clipShape(.rect(cornerRadius: Theme.cardRadius))
    }

    /// The playoffs as a tree. Until a game of them is scheduled, the tree is what the standings give.
    @ViewBuilder private var playoffs: some View {
        if let standings = wnba.standings, let games = wnba.playoffGames {
            let tree = WNBABracket.tree(standings: standings, games: games)
            VStack(spacing: 14) {
                if tree.projected {
                    Text("If the season ended today")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, Theme.margin + 4)
                }
                PlayoffTreeView(tree: tree, halves: []).environment(wnba as LeagueStore)
                PlayoffRules.wnba
            }
        } else {
            LoadingView(failed: wnba.failedPlayoffs || wnba.failedStandings) { await wnba.fetchPlayoffs(force: true) }
                .padding(.horizontal, Theme.margin)
        }
    }

    /// What the line and the letters beside a team say.
    @ViewBuilder private func legend(_ standings: WNBAStandings) -> some View {
        let marks = Set(standings.league.map(\.clincher))
        let known: [(String, String)] = [("*", "Best record of the league"), ("x", "In the playoffs"), ("e", "Out of the race, in grey")]
        VStack(alignment: .leading, spacing: 6) {
            if wnba.table == .league {
                HStack(spacing: 6) {
                    Capsule().fill(.green).frame(width: 14, height: 3)
                    Text("Playoffs: the eight best records, whatever the conference").font(.caption).foregroundStyle(.secondary)
                }
            }
            ForEach(known.filter { marks.contains($0.0) }, id: \.0) { mark in
                HStack(spacing: 6) {
                    Text(mark.0 == "e" ? "" : mark.0).font(.caption.weight(.bold)).foregroundStyle(.tint).frame(width: 14)
                    Text(mark.1).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 4)
    }
}

extension PlayoffRules {
    static let wnba = PlayoffRules(lines: [
        "The eight best records of the league, seeded 1 to 8, whatever their conference.",
        "The 1 plays the 8, the 4 the 5, the 2 the 7, the 3 the 6. The tree is not redrawn after a round.",
        "The first round is the best of three games, the semifinals of five, the finals of seven.",
    ])
}
