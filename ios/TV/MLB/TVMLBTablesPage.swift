import LeagueKit
import MLBKit
import NBAKit
import SwiftUI

/// The tables of an MLB season: the six divisions, the race for the wild cards in each league, the
/// playoffs as they are or would be seeded, and the players ranked on a figure.
struct TVMLBTablesPage: View {
    @Environment(MLBModel.self) private var mlb

    private static let columns = ["W", "L", "PCT", "GB", "HOME", "AWAY", "RS", "RA", "DIFF", "L10", "STRK"]

    private var season: Int {
        min(max(mlb.standingsSeason ?? mlb.statsSeason, MLBStandings.firstSeason), max(mlb.statsSeason, MLBStandings.firstSeason))
    }

    var body: some View {
        @Bindable var mlb = mlb
        let table = mlb.standingsTable, season = season
        TVPage {
            HStack(spacing: 30) {
                Picker("Table", selection: $mlb.standingsTable) {
                    ForEach(MLBTable.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .frame(width: 900)
                Spacer()
                if mlb.statsSeason >= MLBStandings.firstSeason {
                    Menu {
                        Picker("Season", selection: Binding(get: { season }, set: { mlb.standingsSeason = $0 })) {
                            ForEach(Array(stride(from: mlb.statsSeason, through: MLBStandings.firstSeason, by: -1)), id: \.self) { year in
                                Text(String(year)).tag(year)
                            }
                        }
                    } label: {
                        Label(String(season), systemImage: "calendar")
                    }
                }
            }
            .tvMargins()
            .padding(.top, 40)
            .focusSection()
            if mlb.statsSeason == 0 {
                TVLoading(failed: !mlb.failedDays.isEmpty) { await mlb.fetchCurrent() }
            } else {
                switch table {
                case .division, .wildCard:
                    if let standings = mlb.standings[season] {
                        if table == .division { divisions(standings) } else { wildCards(standings) }
                        legend(standings)
                    } else {
                        TVLoading(failed: mlb.failedStandings.contains(season)) { await mlb.fetchStandings(season, force: true) }
                    }
                case .playoffs:
                    playoffs(season)
                case .players:
                    TVMLBLeadersTable(season: season)
                }
            }
        }
        .task(id: [table.rawValue, "\(season)", "\(mlb.statsSeason)"]) {
            if mlb.statsSeason == 0 { await mlb.fetchCurrent() }
            await load(table, season)
        }
    }

    private func load(_ table: MLBTable, _ season: Int) async {
        guard mlb.statsSeason > 0 else { return }
        switch table {
        case .players: await mlb.fetchLeaders(mlb.leaderStat, season: season)
        case .playoffs: await mlb.fetchPlayoffs(season)
        case .division, .wildCard: await mlb.fetchStandings(season)
        }
    }

    /// A team's line: its record, how far behind it is, at home and away, its runs, and how it has done lately.
    private func line(_ line: MLBStanding, id: String? = nil, rank: Int = 0, behind: String) -> TVLine {
        // The letter says what the team has secured; a team with nothing left to play for is dimmed.
        let secured = line.clincher.isEmpty || line.clincher == "e" ? "" : line.clincher
        return TVLine(id: id ?? line.id, rank: rank > 0 ? "\(rank)" : "", mark: .logo(line.team.logo), title: line.team.shortName ?? line.team.name,
                      subtitle: secured.isEmpty ? "" : TVMLBTablesPage.marks.first { $0.mark == secured }?.short ?? secured,
                      values: ["\(line.wins)", "\(line.losses)", line.pct, behind, line.home, line.road, "\(line.runsFor)", "\(line.runsAgainst)",
                               line.diff > 0 ? "+\(line.diff)" : "\(line.diff)", line.lastTen, line.streak],
                      strong: [0, 1], dim: line.clincher == "e", route: line.team.id.isEmpty ? nil : .mlb(.team(line.team.id)))
    }

    // MARK: Divisions

    @ViewBuilder private func divisions(_ standings: MLBStandings) -> some View {
        ForEach(standings.leagues) { league in
            ForEach(league.divisions) { division in
                TVTable(title: division.name, lead: "Team", columns: TVMLBTablesPage.columns,
                        lines: division.teams.enumerated().map { index, team in line(team, rank: index + 1, behind: team.gamesBehind) },
                        columnWidth: 104)
                    .tvMargins()
            }
        }
    }

    // MARK: Wild cards

    /// A league's three division leaders, then the others by record: the first three hold the wild
    /// cards, and the rest are told how far they are from the last one.
    @ViewBuilder private func wildCards(_ standings: MLBStandings) -> some View {
        let columns = ["W", "L", "PCT", "WCGB"] + TVMLBTablesPage.columns.dropFirst(4)
        ForEach(standings.leagues) { league in
            let race = league.wildCard
            TVTable(title: "\(league.name) division leaders", lead: "Team", columns: columns,
                    lines: league.leaders.enumerated().map { index, team in line(team, id: "leader:\(team.id)", rank: index + 1, behind: "-") },
                    columnWidth: 104)
                .tvMargins()
            TVTable(title: "\(league.name) wild cards", lead: "Team", columns: columns,
                    lines: race.prefix(MLBLeague.wildCards).enumerated().map { index, entry in
                        line(entry.standing, rank: index + MLBLeague.wildCards + 1, behind: entry.behind)
                    },
                    columnWidth: 104)
                .tvMargins()
            if race.count > MLBLeague.wildCards {
                TVTable(title: "\(league.name) outside the playoffs", lead: "Team", columns: columns,
                        lines: race.dropFirst(MLBLeague.wildCards).map { line($0.standing, behind: $0.behind) },
                        columnWidth: 104)
                    .tvMargins()
            }
        }
    }

    // MARK: Playoffs

    /// The playoffs as a tree: the wild card series, which the two best division winners of each league
    /// skip, the division series, the championship series and the World Series. Until a game of them is
    /// scheduled, the tree is what the standings give, with under it who still chases a place.
    @ViewBuilder private func playoffs(_ season: Int) -> some View {
        if season < MLBBracket.firstSeason {
            ContentUnavailableView("No tree before \(String(MLBBracket.firstSeason))", systemImage: "trophy",
                                   description: Text("The playoffs had fewer teams and other rounds then."))
                .frame(maxWidth: .infinity, minHeight: 400)
        } else if let standings = mlb.standings[season], let games = mlb.playoffGames[season] {
            let tree = MLBBracket.tree(standings: standings, games: games)
            VStack(alignment: .leading, spacing: 8) {
                TVHeading("\(String(season)) playoffs", subtitle: tree.projected ? "If the season ended today" : "")
                TVBracket(tree: tree, store: mlb)
            }
            if tree.projected { hunt(standings) }
            TVMLBWords(title: "How teams qualify", lines: TVMLBTablesPage.rules.map { ("", $0) }).tvMargins()
        } else {
            TVLoading(failed: mlb.failedPlayoffs.contains(season) || mlb.failedStandings.contains(season)) {
                await mlb.fetchPlayoffs(season, force: true)
            }
        }
    }

    /// The teams outside the six of each league that can still get in.
    @ViewBuilder private func hunt(_ standings: MLBStandings) -> some View {
        let chasing = standings.leagues.map { league in
            (name: league.name, teams: league.wildCard.dropFirst(MLBLeague.wildCards).filter { $0.standing.clincher != "e" })
        }
        if chasing.contains(where: { !$0.teams.isEmpty }) {
            HStack(alignment: .top, spacing: TVLayout.gap) {
                ForEach(chasing, id: \.name) { league in
                    TVTable(title: "\(league.name) · In the hunt", lead: "Team", columns: ["W-L", "Back"],
                            lines: league.teams.isEmpty
                                ? [TVLine(id: "none", title: "No one left in the race")]
                                : league.teams.map { entry in
                                    TVLine(id: entry.id, mark: .logo(entry.standing.team.logo),
                                           title: entry.standing.team.shortName ?? entry.standing.team.name,
                                           values: [entry.standing.record, entry.behind], route: .mlb(.team(entry.standing.team.id)))
                                },
                            columnWidth: 150)
                }
            }
            .tvMargins()
        }
    }

    /// How the twelve teams of the playoffs are had and how they meet.
    private static let rules = [
        "12 teams, 6 from each league.",
        "The 3 division winners are seeded 1 to 3 by record; the 3 best other records are the wild cards, seeded 4 to 6.",
        "The first 2 seeds skip the wild card series: 3 hosts 6 and 4 hosts 5.",
        "No team is seeded again: 1 meets the winner of 4 and 5, 2 the winner of 3 and 6.",
        "Wild card series: best of three, all at the better seed's. Division series: best of five. Championship series and World Series: best of seven.",
    ]

    // MARK: Legend

    /// ESPN's letters for baseball, which are not football's: there "y" is a division, here a wild card.
    private static let marks: [(mark: String, short: String, text: String)] = [
        ("*", "* Best record", "Best record of its league"), ("x", "x Division", "Division won"), ("y", "y Wild card", "Wild card"),
        ("z", "z Playoffs", "In the playoffs"), ("e", "", "Out of the race: dimmed"),
    ]

    /// What the letters beside a team say, when one is there to explain.
    private func legend(_ standings: MLBStandings) -> some View {
        let found = Set(standings.leagues.flatMap { $0.divisions.flatMap { $0.teams.map(\.clincher) } })
        var lines = TVMLBTablesPage.marks.filter { found.contains($0.mark) }.map { (label: $0.mark == "e" ? "" : $0.mark, text: $0.text) }
        if mlb.standingsTable == .wildCard {
            lines.insert(("", "Playoffs: three division winners, then three wild cards"), at: 0)
        }
        return Group {
            if !lines.isEmpty { TVMLBWords(title: "Legend", lines: lines).tvMargins() }
        }
    }
}

/// The players of the league ranked on a figure, which is picked above them: the best 25.
struct TVMLBLeadersTable: View {
    /// The season, by the year it is played in.
    let season: Int
    @Environment(MLBModel.self) private var mlb

    var body: some View {
        let stat = mlb.leaderStat
        let key = MLBLeaderKey(stat: stat, season: season)
        VStack(alignment: .leading, spacing: 20) {
            ScrollView(.horizontal) {
                HStack(spacing: 16) {
                    ForEach(MLBLeaderStat.allCases, id: \.self) { option in
                        Button(option.title) { mlb.leaderStat = option }
                            .tint(option == stat ? Color.accentColor : nil)
                            .fontWeight(option == stat ? .bold : .regular)
                    }
                }
                .padding(.horizontal, TVLayout.side)
                .padding(.vertical, 20)
            }
            .scrollClipDisabled()
            .focusSection()
            if let leaders = mlb.leaders[key] {
                TVTable(title: "\(stat.title) · \(String(season))", lead: "Player", columns: ["GP", stat.unit],
                        lines: leaders.map { leader in
                            TVLine(id: leader.id, rank: "\(leader.rank)", mark: .headshot(leader.headshot ?? TVMLB.headshot(leader.athlete)),
                                   title: leader.name, subtitle: [leader.team, leader.pos].filter { !$0.isEmpty }.joined(separator: " · "),
                                   values: [leader.games, leader.value], strong: [1], route: TVMLB.player(leader.athlete))
                        },
                        columnWidth: 180)
                    .tvMargins()
            } else {
                TVLoading(failed: mlb.failedLeaders.contains(key)) { await mlb.fetchLeaders(stat, season: season, force: true) }
            }
        }
        .task(id: key) { await mlb.fetchLeaders(stat, season: season) }
    }
}
