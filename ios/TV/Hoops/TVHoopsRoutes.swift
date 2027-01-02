import HoopsKit
import LeagueKit
import NBAKit
import SwiftUI

/// The page of a basketball route on Apple TV, for the league whose model is in the environment: the
/// WNBA's or the colleges'.
struct TVHoopsRouteView: View {
    let route: HoopsRoute
    @Environment(HoopsModel.self) private var hoops

    var body: some View {
        switch route {
        case .game(let id): TVHoopsGamePage(id: id)
        case .team(let id): TVHoopsTeamPage(id: id)
        case .player(let id): TVAthletePage(store: hoops, id: id)
        }
    }
}

/// The top of a league's tables: which table shows, and the season they are about.
struct TVHoopsTablesBar<Table: Hashable>: View {
    let tables: [Table]
    let title: (Table) -> String
    @Binding var selection: Table
    /// "2026", "2026-27"
    var season = ""

    var body: some View {
        HStack(spacing: 30) {
            Picker("Table", selection: $selection) {
                ForEach(tables, id: \.self) { Text(title($0)).tag($0) }
            }
            .pickerStyle(.segmented)
            .frame(width: 900)
            Spacer()
            Text(season).font(.headline).monospacedDigit().foregroundStyle(.secondary)
        }
        .tvMargins()
        .padding(.top, 40)
        .focusSection()
    }
}

/// The players of a basketball league ranked on a figure, which is picked above them. The league is the
/// one whose model is in the environment.
struct TVHoopsLeaders: View {
    @Environment(HoopsModel.self) private var hoops

    var body: some View {
        let stat = hoops.leaderStat
        VStack(alignment: .leading, spacing: 20) {
            ScrollView(.horizontal) {
                HStack(spacing: 16) {
                    ForEach(HoopsLibrary.leaderStats, id: \.self) { option in
                        Button(option.title) { hoops.leaderStat = option }
                            .tint(option == stat ? Color.accentColor : nil)
                            .fontWeight(option == stat ? .bold : .regular)
                    }
                }
                .padding(.horizontal, TVLayout.side)
                .padding(.vertical, 20)
            }
            .scrollClipDisabled()
            .focusSection()
            if let leaders = hoops.leaders[stat] {
                TVTable(title: stat.title, lead: "Player", columns: ["GP", stat.unit],
                        lines: leaders.map { leader in
                            TVLine(id: leader.id, rank: "\(leader.rank)", mark: .headshot(leader.headshot), title: leader.name,
                                   subtitle: [leader.team, leader.pos].filter { !$0.isEmpty }.joined(separator: " · "),
                                   values: [leader.games, leader.value], strong: [1],
                                   route: leader.athlete.isEmpty ? nil : hoops.route(.player(leader.athlete)))
                        },
                        columnWidth: 160)
                    .tvMargins()
            } else {
                TVLoading(failed: hoops.failedLeaders.contains(stat)) { await hoops.fetchLeaders(stat, force: true) }
            }
        }
        .task(id: stat) { await hoops.fetchLeaders(stat) }
    }
}

/// How the teams of a tournament or of the playoffs qualify, in a few sentences under its tree.
struct TVHoopsRules: View {
    let lines: [String]

    var body: some View {
        TVBlock {
            VStack(alignment: .leading, spacing: 10) {
                Text("HOW TEAMS QUALIFY").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                ForEach(lines, id: \.self) { line in
                    Text(line).font(.callout).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .tvMargins()
    }
}
