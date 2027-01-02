import LeagueKit
import NBAKit
import NHLKit
import SwiftUI

/// The tables of an NHL season: the four divisions, the race for the wild cards in each conference, the
/// playoffs as a bracket, and the players ranked on a figure.
struct TVNHLTablesPage: View {
    @Environment(NHLModel.self) private var nhl

    static let columns = ["GP", "W", "L", "OTL", "PTS", "RW", "GF", "GA", "DIFF", "HOME", "AWAY", "L10", "STRK"]
    /// What the letter beside a team says it has secured.
    static let clinched = ["*": "Best record of the league", "z": "Best record of its conference", "y": "Division won",
                           "x": "In the playoffs", "e": "Out of the race"]

    /// The season on screen, by the year it ends: the one picked, among those the league has its four divisions in.
    private var season: Int {
        min(max(nhl.standingsSeason ?? nhl.statsSeason, NHLStandings.firstSeason), max(nhl.statsSeason, NHLStandings.firstSeason))
    }

    private struct Shown: Hashable {
        let table: NHLTable
        let season: Int
        /// The latest season is known: until then there is nothing to ask for.
        let ready: Bool
    }

    var body: some View {
        @Bindable var nhl = nhl
        let table = nhl.standingsTable, season = season
        TVPage {
            HStack(spacing: 30) {
                Picker("Table", selection: $nhl.standingsTable) {
                    ForEach(NHLTable.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .frame(width: 900)
                Spacer()
                if nhl.statsSeason >= NHLStandings.firstSeason {
                    Menu {
                        Picker("Season", selection: Binding(get: { season }, set: { nhl.standingsSeason = $0 })) {
                            ForEach(Array(stride(from: nhl.statsSeason, through: NHLStandings.firstSeason, by: -1)), id: \.self) { year in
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
            if nhl.statsSeason == 0 {
                TVLoading(failed: !nhl.failedDays.isEmpty) { await nhl.fetchCurrent() }
            } else {
                switch table {
                case .players:
                    TVNHLLeadersTable(season: season)
                case .playoffs:
                    playoffs(season)
                case .division, .wildCard:
                    if let standings = nhl.standings[season] {
                        if table == .division { divisions(standings) } else { wildCards(standings) }
                        Text("PTS: two points a win, one a loss in overtime or in a shootout (OTL). RW: wins in regulation, which break a tie.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .tvMargins()
                    } else {
                        TVLoading(failed: nhl.failedStandings.contains(season)) { await nhl.fetchStandings(season, force: true) }
                    }
                }
            }
        }
        .task(id: Shown(table: table, season: season, ready: nhl.statsSeason > 0)) {
            if nhl.statsSeason == 0 { await nhl.fetchCurrent() }
            guard nhl.statsSeason > 0 else { return }
            switch table {
            case .players: break
            case .playoffs: await nhl.fetchPlayoffs(season)
            case .division, .wildCard: await nhl.fetchStandings(season)
            }
        }
    }

    /// A team's line of the standings. It opens the team.
    private func line(_ team: NHLStanding, rank: Int, id: String? = nil) -> TVLine {
        TVLine(id: id ?? team.id, rank: "\(rank)", mark: .logo(team.team.logo), title: team.team.shortName ?? team.team.name,
               subtitle: TVNHLTablesPage.clinched[team.clincher] ?? "",
               values: ["\(team.games)", "\(team.wins)", "\(team.losses)", "\(team.overtimeLosses)", "\(team.points)", "\(team.regulationWins)",
                        "\(team.goalsFor)", "\(team.goalsAgainst)", team.diff > 0 ? "+\(team.diff)" : "\(team.diff)",
                        team.home, team.road, team.lastTen, team.streak],
               strong: [4], dim: team.clincher == "e", route: team.team.id.isEmpty ? nil : .nhl(.team(team.team.id)))
    }

    private func table(_ title: String, _ lines: [TVLine]) -> some View {
        TVTable(title: title, lead: "Team", columns: TVNHLTablesPage.columns, lines: lines, columnWidth: 96).tvMargins()
    }

    // MARK: Divisions

    private func divisions(_ standings: NHLStandings) -> some View {
        ForEach(standings.conferences) { conference in
            ForEach(conference.divisions) { division in
                table("\(division.name) Division", division.teams.enumerated().map { line($1, rank: $0 + 1) })
            }
        }
    }

    // MARK: Wild cards

    /// A conference as the playoffs take it: the first three of each division, then the others by points,
    /// the first two of whom hold the wild cards.
    private func wildCards(_ standings: NHLStandings) -> some View {
        ForEach(standings.conferences) { conference in
            let race = conference.wildCard
            VStack(alignment: .leading, spacing: 20) {
                TVHeading("\(conference.name) Conference", subtitle: "The first three of each division, then two wild cards")
                ForEach(conference.divisions) { division in
                    table(division.name, division.top.enumerated().map { line($1, rank: $0 + 1, id: "top:\($1.id)") })
                }
                table("Wild cards", race.prefix(NHLConference.wildCards).enumerated().map { line($1, rank: $0 + 1) })
                if race.count > NHLConference.wildCards {
                    table("Outside the playoffs", race.dropFirst(NHLConference.wildCards).enumerated().map {
                        line($1, rank: $0 + 1 + NHLConference.wildCards)
                    })
                }
            }
        }
    }

    // MARK: Playoffs

    /// The playoffs as a bracket: two rounds inside each division, the conference finals and the Stanley
    /// Cup final. Until a game of them is scheduled, the bracket is what the standings give.
    @ViewBuilder private func playoffs(_ season: Int) -> some View {
        if let standings = nhl.standings[season], let games = nhl.playoffGames[season] {
            let tree = NHLBracket.tree(standings: standings, games: games)
            if tree.isEmpty {
                ContentUnavailableView("No playoffs yet", systemImage: "trophy").frame(maxWidth: .infinity, minHeight: 500)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    TVHeading("Stanley Cup playoffs", subtitle: tree.projected ? "If the season ended today" : Season.label(season))
                    TVBracket(tree: tree, store: nhl)
                }
                TVBlock {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("HOW IT WORKS").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        Text("Each conference sends the first three teams of its two divisions and two wild cards. The division winner with the better record meets the second wild card, the other the first. Every series is the best of seven.")
                            .font(.callout)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .tvMargins()
            }
        } else {
            TVLoading(failed: nhl.failedPlayoffs.contains(season) || nhl.failedStandings.contains(season)) {
                await nhl.fetchPlayoffs(season, force: true)
            }
        }
    }
}

/// The players of the league ranked on a figure, which is picked above them.
struct TVNHLLeadersTable: View {
    /// The season, by the year it ends.
    let season: Int
    @Environment(NHLModel.self) private var nhl

    var body: some View {
        let stat = nhl.leaderStat
        let key = NHLLeaderKey(stat: stat, season: season)
        VStack(alignment: .leading, spacing: 20) {
            ScrollView(.horizontal) {
                HStack(spacing: 16) {
                    ForEach(NHLLeaderStat.allCases, id: \.self) { option in
                        Button(option.title) { nhl.leaderStat = option }
                            .tint(option == stat ? Color.accentColor : nil)
                            .fontWeight(option == stat ? .bold : .regular)
                    }
                }
                .padding(.horizontal, TVLayout.side)
                .padding(.vertical, 20)
            }
            .scrollClipDisabled()
            .focusSection()
            if let leaders = nhl.leaders[key] {
                TVTable(title: "\(stat.title) · \(Season.label(season))", lead: "Player", columns: ["GP", stat.unit],
                        lines: leaders.map { leader in
                            TVLine(id: leader.id, rank: "\(leader.rank)", mark: .headshot(leader.headshot ?? TVNHL.headshot(leader.athlete)),
                                   title: leader.name, subtitle: [leader.team, leader.pos].filter { !$0.isEmpty }.joined(separator: " · "),
                                   values: [leader.games, leader.value], strong: [1], route: TVNHL.player(leader.athlete))
                        },
                        columnWidth: 160)
                    .tvMargins()
            } else {
                TVLoading(failed: nhl.failedLeaders.contains(key)) { await nhl.fetchLeaders(stat, season: season, force: true) }
            }
        }
        .task(id: key) { await nhl.fetchLeaders(stat, season: season) }
    }
}
