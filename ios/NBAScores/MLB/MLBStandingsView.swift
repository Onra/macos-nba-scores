import LeagueKit
import MLBKit
import NBAKit
import SwiftUI

/// The tables of an MLB season: the six divisions, the race for the wild cards in each league, the
/// playoffs as they would be seeded, and the players ranked on a figure.
struct MLBStandingsView: View {
    @Environment(MLBModel.self) private var mlb

    static let columns = ["W", "L", "PCT", "GB", "HOME", "AWAY", "RS", "RA", "DIFF", "L10", "STRK"]
    static let widths: [CGFloat] = [36, 36, 48, 44, 54, 54, 44, 44, 50, 46, 48]

    private var season: Int { min(max(mlb.standingsSeason ?? mlb.statsSeason, MLBStandings.firstSeason), max(mlb.statsSeason, MLBStandings.firstSeason)) }

    var body: some View {
        @Bindable var mlb = mlb
        let table = mlb.standingsTable, season = season
        ScrollView {
            VStack(spacing: 18) {
                Picker("Table", selection: $mlb.standingsTable) {
                    ForEach(MLBTable.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .padding(.horizontal, Theme.margin)
                if mlb.statsSeason == 0 {
                    LoadingView(failed: !mlb.failedDays.isEmpty) { await mlb.fetchCurrent() }
                } else if table == .players {
                    MLBLeadersView(season: season)
                } else if table == .playoffs {
                    playoffs(season)
                } else {
                    Columns(minWidth: 600) {
                        if let standings = mlb.standings[season] {
                            if table == .division { divisions(standings) } else { wildCards(standings) }
                            legend(standings).fullRow()
                        } else {
                            LoadingView(failed: mlb.failedStandings.contains(season)) { await mlb.fetchStandings(season, force: true) }.fullRow()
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
            ToolbarItem(placement: .topBarTrailing) { seasonMenu }
            #if !os(tvOS)
            ToolbarSpacer(.fixed, placement: .topBarTrailing)
            #endif
            ToolbarItem(placement: .topBarTrailing) { SportMenu() }
        }
        .refreshable { await load(table, season, force: true) }
        .task(id: [table.rawValue, "\(season)"]) { await load(table, season) }
    }

    private func load(_ table: MLBTable, _ season: Int, force: Bool = false) async {
        guard season > 0 else { return }
        if table == .players {
            await mlb.fetchLeaders(mlb.leaderStat, season: season, force: force)
        } else if table == .playoffs {
            await mlb.fetchPlayoffs(season, force: force)
        } else {
            await mlb.fetchStandings(season, force: force)
        }
    }

    /// Every season since ESPN's standings have the six divisions.
    private var seasonMenu: some View {
        let season = season
        return Menu {
            if mlb.statsSeason >= MLBStandings.firstSeason {
                Picker("Season", selection: Binding(get: { season }, set: { mlb.standingsSeason = $0 })) {
                    ForEach(Array(stride(from: mlb.statsSeason, through: MLBStandings.firstSeason, by: -1)), id: \.self) { year in
                        Text(String(year)).tag(year)
                    }
                }
            }
        } label: {
            Text(season > 0 ? String(season) : "Season").font(.subheadline.weight(.semibold)).monospacedDigit()
        }
    }

    private func cells(_ line: MLBStanding, behind: String) -> [StatCell] {
        [StatCell("\(line.wins)", bold: true), StatCell("\(line.losses)", bold: true), StatCell(line.pct), StatCell(behind),
         StatCell(line.home), StatCell(line.road), StatCell("\(line.runsFor)"), StatCell("\(line.runsAgainst)"),
         StatCell(line.diff > 0 ? "+\(line.diff)" : "\(line.diff)"), StatCell(line.lastTen), StatCell(line.streak)]
    }

    // MARK: Divisions

    @ViewBuilder private func divisions(_ standings: MLBStandings) -> some View {
        ForEach(standings.leagues) { league in
            ForEach(league.divisions) { division in
                let rows: [StatRow<MLBStanding>] = [.header(division.name)] + division.teams.map { line in
                    StatRow(id: line.id, item: line, cells: cells(line, behind: line.gamesBehind), route: .mlb(.team(line.team.id)))
                }
                table(rows, columns: MLBStandingsView.columns)
            }
        }
    }

    // MARK: Wild cards

    /// A league's three division leaders, then the others by record: the first three hold the wild
    /// cards, under whom a line is drawn, and the rest are told how far they are from the last one.
    @ViewBuilder private func wildCards(_ standings: MLBStandings) -> some View {
        ForEach(standings.leagues) { league in
            let leaders: [StatRow<MLBStanding>] = [.header("\(league.name) division leaders")] + league.leaders.map { line in
                StatRow(id: "leader:\(line.id)", item: line, cells: cells(line, behind: "-"), route: .mlb(.team(line.team.id)))
            }
            let race = league.wildCard
            let chasers: [StatRow<MLBStanding>] = [.header("\(league.name) wild card")] + race.enumerated().map { index, entry in
                StatRow(id: entry.id, item: entry.standing, cells: cells(entry.standing, behind: entry.behind),
                        route: .mlb(.team(entry.standing.team.id)), cut: index == MLBLeague.wildCards - 1 ? .green : nil)
            }
            table(leaders + chasers, columns: ["W", "L", "PCT", "WCGB"] + MLBStandingsView.columns.dropFirst(4))
        }
    }

    private func table(_ rows: [StatRow<MLBStanding>], columns: [String]) -> some View {
        StatTable(columns: columns, widths: MLBStandingsView.widths, leadWidth: 156, rowHeight: 42, rows: rows) { line in
            HStack(spacing: 8) {
                Logo(url: line.team.logo, size: 26)
                Text(line.team.shortName ?? line.team.name).font(.subheadline.weight(.medium))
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

    // MARK: Playoffs

    /// The playoffs as a tree: the wild card series, which the two best division winners of each league
    /// skip, the division series, the championship series and the World Series. Until a game of them is
    /// scheduled, the tree is what the standings give, with under it who still chases a place.
    @ViewBuilder private func playoffs(_ season: Int) -> some View {
        if season < MLBBracket.firstSeason {
            ContentUnavailableView("No tree before \(String(MLBBracket.firstSeason))", systemImage: "trophy",
                                   description: Text("The playoffs had fewer teams and other rounds then."))
                .padding(.top, 30)
        } else if let standings = mlb.standings[season], let games = mlb.playoffGames[season] {
            let tree = MLBBracket.tree(standings: standings, games: games)
            VStack(spacing: 14) {
                if tree.projected {
                    Text("If the season ended today")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, Theme.margin + 4)
                }
                PlayoffTreeView(tree: tree, halves: standings.leagues.map(\.name)).environment(mlb as LeagueStore)
                if tree.projected { hunt(standings).padding(.horizontal, Theme.margin) }
                PlayoffRules.mlb
            }
        } else {
            LoadingView(failed: mlb.failedPlayoffs.contains(season) || mlb.failedStandings.contains(season)) {
                await mlb.fetchPlayoffs(season, force: true)
            }
            .padding(.horizontal, Theme.margin)
        }
    }

    /// The teams outside the six of each league that can still get in.
    @ViewBuilder private func hunt(_ standings: MLBStandings) -> some View {
        ForEach(standings.leagues) { league in
            let chasing = league.wildCard.dropFirst(MLBLeague.wildCards).filter { $0.standing.clincher != "e" }
            if !chasing.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    Caption("\(league.name) · In the hunt").padding(.bottom, 6)
                    ForEach(Array(chasing)) { entry in
                        PaneLink(value: Route.mlb(.team(entry.standing.team.id))) {
                            HStack(spacing: 8) {
                                Logo(url: entry.standing.team.logo, size: 26)
                                Text(entry.standing.team.shortName ?? entry.standing.team.name).font(.subheadline.weight(.medium)).lineLimit(1)
                                Text(entry.standing.record).font(.caption).monospacedDigit().foregroundStyle(.secondary)
                                Spacer(minLength: 0)
                                Text("\(entry.behind) back").font(.caption).monospacedDigit().foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 9)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.flat)
                        if entry.id != chasing.last?.id { Divider() }
                    }
                }
                .card()
            }
        }
    }

    /// What the letters beside a team say, when one is there to explain.
    @ViewBuilder private func legend(_ standings: MLBStandings) -> some View {
        let marks = Set(standings.leagues.flatMap { $0.divisions.flatMap { $0.teams.map(\.clincher) } })
        // ESPN's letters for baseball are not football's: there "y" is a division, here a wild card.
        let known: [(String, String)] = [("*", "Best record of its league"), ("x", "Division won"), ("y", "Wild card"), ("z", "In the playoffs"), ("e", "Out of the race, in grey")]
        let shown = known.filter { marks.contains($0.0) }
        if !shown.isEmpty || mlb.standingsTable == .wildCard {
            VStack(alignment: .leading, spacing: 6) {
                if mlb.standingsTable == .wildCard {
                    HStack(spacing: 6) {
                        Capsule().fill(.green).frame(width: 14, height: 3)
                        Text("Playoffs: three division winners, then three wild cards").font(.caption).foregroundStyle(.secondary)
                    }
                }
                ForEach(shown, id: \.0) { mark in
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
}

/// The players of the league ranked on a figure: the figures side by side on top, the best 25 under them.
struct MLBLeadersView: View {
    /// The season, by the year it is played in.
    let season: Int
    @Environment(MLBModel.self) private var mlb

    var body: some View {
        let stat = mlb.leaderStat
        let key = MLBLeaderKey(stat: stat, season: season)
        VStack(spacing: 14) {
            ScrollViewReader { proxy in
                ScrollView(.horizontal) {
                    HStack(spacing: 6) {
                        ForEach(MLBLeaderStat.allCases, id: \.self) { option in
                            Button {
                                withAnimation(.snappy) { mlb.leaderStat = option }
                            } label: {
                                Text(option.title)
                                    .font(.footnote.weight(option == stat ? .semibold : .regular))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background(option == stat ? AnyShapeStyle(.tint.opacity(0.16)) : AnyShapeStyle(Theme.card), in: .capsule)
                                    .foregroundStyle(option == stat ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                            }
                            .buttonStyle(.flat)
                            .id(option)
                        }
                    }
                    .padding(.horizontal, Theme.margin)
                }
                .scrollIndicators(.hidden)
                .onAppear { proxy.scrollTo(stat, anchor: .center) }
            }
            Group {
                if let leaders = mlb.leaders[key] {
                    Rows(leaders) { leader in
                        LeaderRow(leader: leader, unit: stat.unit, route: .mlb(.player(leader.athlete)))
                    }
                    .modifier(InsetCard())
                } else {
                    LoadingView(failed: mlb.failedLeaders.contains(key)) {
                        await mlb.fetchLeaders(stat, season: season, force: true)
                    }
                }
            }
            .padding(.horizontal, Theme.margin)
        }
        .sensoryFeedback(.selection, trigger: stat)
        .task(id: key) { await mlb.fetchLeaders(stat, season: season) }
    }
}
