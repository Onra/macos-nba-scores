import LeagueKit
import NBAKit
import NHLKit
import SwiftUI

/// The tables of an NHL season: the four divisions, the race for the wild cards in each conference, the
/// playoffs as a tree, and the players ranked on a figure.
struct NHLStandingsView: View {
    @Environment(NHLModel.self) private var nhl

    static let columns = ["GP", "W", "L", "OTL", "PTS", "RW", "GF", "GA", "DIFF", "HOME", "AWAY", "L10", "STRK"]
    static let widths: [CGFloat] = [34, 34, 34, 38, 42, 36, 40, 40, 48, 62, 62, 56, 48]

    private var season: Int { min(max(nhl.standingsSeason ?? nhl.statsSeason, NHLStandings.firstSeason), max(nhl.statsSeason, NHLStandings.firstSeason)) }

    var body: some View {
        @Bindable var nhl = nhl
        let table = nhl.standingsTable, season = season
        ScrollView {
            VStack(spacing: 18) {
                Picker("Table", selection: $nhl.standingsTable) {
                    ForEach(NHLTable.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .padding(.horizontal, Theme.margin)
                if nhl.statsSeason == 0 {
                    LoadingView(failed: !nhl.failedDays.isEmpty) { await nhl.fetchCurrent() }
                } else if table == .players {
                    NHLLeadersView(season: season)
                } else if table == .playoffs {
                    playoffs(season)
                } else {
                    Columns(minWidth: 600) {
                        if let standings = nhl.standings[season] {
                            if table == .division { divisions(standings) } else { wildCards(standings) }
                            legend(standings).fullRow()
                        } else {
                            LoadingView(failed: nhl.failedStandings.contains(season)) { await nhl.fetchStandings(season, force: true) }.fullRow()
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

    private func load(_ table: NHLTable, _ season: Int, force: Bool = false) async {
        guard season > 0 else { return }
        switch table {
        case .players: await nhl.fetchLeaders(nhl.leaderStat, season: season, force: force)
        case .playoffs: await nhl.fetchPlayoffs(season, force: force)
        default: await nhl.fetchStandings(season, force: force)
        }
    }

    /// Every season since the league has its four divisions and its wild cards.
    private var seasonMenu: some View {
        let season = season
        return Menu {
            if nhl.statsSeason >= NHLStandings.firstSeason {
                Picker("Season", selection: Binding(get: { season }, set: { nhl.standingsSeason = $0 })) {
                    ForEach(Array(stride(from: nhl.statsSeason, through: NHLStandings.firstSeason, by: -1)), id: \.self) { year in
                        Text(Season.label(year)).tag(year)
                    }
                }
            }
        } label: {
            Text(season > 0 ? Season.label(season) : "Season").font(.subheadline.weight(.semibold)).monospacedDigit()
        }
    }

    private func row(_ line: NHLStanding, id: String? = nil, cut: Color? = nil) -> StatRow<NHLStanding> {
        StatRow(id: id ?? line.id, item: line,
                cells: [StatCell("\(line.games)"), StatCell("\(line.wins)"), StatCell("\(line.losses)"), StatCell("\(line.overtimeLosses)"),
                        StatCell("\(line.points)", bold: true), StatCell("\(line.regulationWins)"), StatCell("\(line.goalsFor)"),
                        StatCell("\(line.goalsAgainst)"), StatCell(line.diff > 0 ? "+\(line.diff)" : "\(line.diff)"),
                        StatCell(line.home), StatCell(line.road), StatCell(line.lastTen), StatCell(line.streak)],
                route: .nhl(.team(line.team.id)), cut: cut)
    }

    // MARK: Divisions

    @ViewBuilder private func divisions(_ standings: NHLStandings) -> some View {
        ForEach(standings.conferences) { conference in
            ForEach(conference.divisions) { division in
                table([.header(division.name)] + division.teams.map { row($0) })
            }
        }
    }

    // MARK: Wild cards

    /// A conference as the playoffs take it: the first three of each division, then the others by points,
    /// the first two of whom hold the wild cards, under whom a line is drawn.
    @ViewBuilder private func wildCards(_ standings: NHLStandings) -> some View {
        ForEach(standings.conferences) { conference in
            let race = conference.wildCard
            let rows = conference.divisions.flatMap { division in
                [StatRow<NHLStanding>.header(division.name)] + division.top.map { row($0, id: "top:\($0.id)") }
            } + [.header("\(conference.name) wild card")] + race.enumerated().map { index, line in
                row(line, cut: index == NHLConference.wildCards - 1 ? .green : nil)
            }
            table(rows)
        }
    }

    private func table(_ rows: [StatRow<NHLStanding>]) -> some View {
        StatTable(columns: NHLStandingsView.columns, widths: NHLStandingsView.widths, leadWidth: 156, rowHeight: 42, rows: rows) { line in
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

    /// The playoffs as a tree: two rounds inside each division, the conference finals and the Stanley
    /// Cup final. Until a game of them is scheduled, the tree is what the standings give.
    @ViewBuilder private func playoffs(_ season: Int) -> some View {
        if let standings = nhl.standings[season], let games = nhl.playoffGames[season] {
            let tree = NHLBracket.tree(standings: standings, games: games)
            VStack(spacing: 14) {
                if tree.projected {
                    Text("If the season ended today")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, Theme.margin + 4)
                }
                PlayoffTreeView(tree: tree, halves: standings.conferences.map { $0.name.replacingOccurrences(of: "ern", with: "") })
                    .environment(nhl as LeagueStore)
                PlayoffRules.nhl
            }
        } else {
            LoadingView(failed: nhl.failedPlayoffs.contains(season) || nhl.failedStandings.contains(season)) {
                await nhl.fetchPlayoffs(season, force: true)
            }
            .padding(.horizontal, Theme.margin)
        }
    }

    /// What the letters beside a team say, when one is there to explain.
    @ViewBuilder private func legend(_ standings: NHLStandings) -> some View {
        let marks = Set(standings.conferences.flatMap { $0.divisions.flatMap { $0.teams.map(\.clincher) } })
        let known: [(String, String)] = [("*", "Best record of the league"), ("z", "Best record of its conference"), ("y", "Division won"), ("x", "In the playoffs"), ("e", "Out of the race, in grey")]
        let shown = known.filter { marks.contains($0.0) }
        VStack(alignment: .leading, spacing: 6) {
            Text("PTS: two points a win, one a loss in overtime or in a shootout (OTL). RW: wins in regulation, which break a tie.")
                .font(.caption).foregroundStyle(.secondary)
            if nhl.standingsTable == .wildCard {
                HStack(spacing: 6) {
                    Capsule().fill(.green).frame(width: 14, height: 3)
                    Text("Playoffs: the first three of each division, then two wild cards").font(.caption).foregroundStyle(.secondary)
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

/// The players of the league ranked on a figure: the figures side by side on top, the best 25 under them.
struct NHLLeadersView: View {
    /// The season, by the year it ends.
    let season: Int
    @Environment(NHLModel.self) private var nhl

    var body: some View {
        let stat = nhl.leaderStat
        let key = NHLLeaderKey(stat: stat, season: season)
        VStack(spacing: 14) {
            ScrollViewReader { proxy in
                ScrollView(.horizontal) {
                    HStack(spacing: 6) {
                        ForEach(NHLLeaderStat.allCases, id: \.self) { option in
                            Button {
                                withAnimation(.snappy) { nhl.leaderStat = option }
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
                if let leaders = nhl.leaders[key] {
                    Rows(leaders) { leader in
                        LeaderRow(leader: leader, unit: stat.unit, route: .nhl(.player(leader.athlete)))
                    }
                    .modifier(InsetCard())
                } else {
                    LoadingView(failed: nhl.failedLeaders.contains(key)) {
                        await nhl.fetchLeaders(stat, season: season, force: true)
                    }
                }
            }
            .padding(.horizontal, Theme.margin)
        }
        .sensoryFeedback(.selection, trigger: stat)
        .task(id: key) { await nhl.fetchLeaders(stat, season: season) }
    }
}
