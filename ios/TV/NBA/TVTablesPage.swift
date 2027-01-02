import NBAKit
import SwiftUI

/// The tables of the NBA: the standings of a season, the Cup, the playoffs, and the players ranked on a figure.
struct TVTablesPage: View {
    @Environment(AppModel.self) private var model

    private var season: Int { model.standingsSeason ?? model.latestSeason }
    private var table: Table { model.standingsTable ?? .season }

    var body: some View {
        @Bindable var model = model
        let key = TableKey(table: table, season: season)
        TVPage {
            HStack(spacing: 30) {
                Picker("Table", selection: Binding(get: { table }, set: { model.standingsTable = $0 })) {
                    ForEach(Table.allCases.filter { season >= $0.firstSeason }, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .frame(width: 900)
                Spacer()
                if model.latestSeason >= table.firstSeason {
                    Menu {
                        Picker("Season", selection: Binding(get: { season }, set: { model.standingsSeason = $0 })) {
                            ForEach(Array(stride(from: model.latestSeason, through: table.firstSeason, by: -1)), id: \.self) { year in
                                Text(Season.label(year)).tag(year)
                            }
                        }
                    } label: {
                        Label(Season.label(season), systemImage: "calendar")
                    }
                }
            }
            .tvMargins()
            .padding(.top, 40)
            .focusSection()
            switch table {
            case .season:
                if let standings = model.standings[season] {
                    HStack(alignment: .top, spacing: TVLayout.gap) {
                        ForEach(standings.conferences) { conference in
                            TVTable(title: conference.name, lead: "Team", columns: ["W-L", "PCT", "GB", "L10", "STRK"],
                                    lines: conference.teams.map { team in
                                        TVLine(id: team.id, rank: "\(team.seed)", mark: .logo(team.team.logo), title: team.team.name,
                                               values: [team.record, team.pct, team.gamesBehind, team.lastTen, team.streak], strong: [0],
                                               route: team.team.id.isEmpty ? nil : .team(team.team.id, season == model.latestSeason ? 0 : season))
                                    },
                                    columnWidth: 96)
                        }
                    }
                    .tvMargins()
                } else {
                    TVLoading(failed: model.failedTables.contains(key)) { await model.fetch(key, force: true) }
                }
            case .cup, .playoffs:
                TVBracketPage(key: key, embedded: true)
            case .players:
                TVLeadersTable(season: season)
            }
        }
        .task(id: key) { await model.fetch(key) }
    }
}

/// The players of the league ranked on a figure, which is picked above them.
struct TVLeadersTable: View {
    let season: Int
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        let key = LeaderKey(stat: model.leaderStat, season: season)
        VStack(alignment: .leading, spacing: 20) {
            ScrollView(.horizontal) {
                HStack(spacing: 16) {
                    ForEach(LeaderStat.allCases, id: \.self) { stat in
                        Button(stat.title) { model.leaderStat = stat }
                            .tint(stat == model.leaderStat ? Color.accentColor : nil)
                            .fontWeight(stat == model.leaderStat ? .bold : .regular)
                    }
                }
                .padding(.horizontal, TVLayout.side)
                .padding(.vertical, 20)
            }
            .scrollClipDisabled()
            .focusSection()
            if let leaders = model.leaders[key] {
                TVTable(title: model.leaderStat.title, lead: "Player", columns: ["GP", model.leaderStat.unit],
                        lines: leaders.map { leader in
                            TVLine(id: leader.id, rank: "\(leader.rank)", mark: .headshot(leader.headshot), title: leader.name,
                                   subtitle: [leader.team, leader.pos].filter { !$0.isEmpty }.joined(separator: " · "),
                                   values: [leader.games, leader.value], strong: [1], route: leader.athlete.isEmpty ? nil : .player(leader.athlete))
                        },
                        columnWidth: 160)
                    .tvMargins()
            } else {
                TVLoading(failed: model.failedLeaders.contains(key)) { await model.fetchLeaders(model.leaderStat, season: season, force: true) }
            }
        }
        .task(id: key) { await model.fetchLeaders(model.leaderStat, season: season) }
    }
}
