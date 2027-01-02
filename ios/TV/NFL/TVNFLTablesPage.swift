import LeagueKit
import NBAKit
import NFLKit
import SwiftUI

/// The tables of an NFL season: the eight divisions, the two conferences as the playoffs would seed
/// them, the playoffs themselves, and the players ranked on a figure.
struct TVNFLTablesPage: View {
    @Environment(NFLModel.self) private var nfl

    /// The playoffs once they have started, the divisions the rest of the year.
    private var table: NFLTable { nfl.standingsTable ?? (nfl.week(nfl.currentWeek)?.type == 3 ? .playoffs : .division) }
    private var season: Int { min(max(nfl.standingsSeason ?? nfl.season, NFLStandings.firstSeason), max(nfl.season, NFLStandings.firstSeason)) }

    var body: some View {
        let table = table, season = season
        TVPage {
            top(table, season)
            if nfl.season == 0 {
                TVLoading(failed: !nfl.failedWeeks.isEmpty) { await nfl.fetchCurrent() }
            } else {
                switch table {
                case .division, .conference:
                    if let standings = nfl.standings[season] {
                        if table == .division { divisions(standings) } else { conferences(standings) }
                    } else {
                        TVLoading(failed: nfl.failedStandings.contains(season)) { await nfl.fetchStandings(season, force: true) }
                    }
                case .playoffs:
                    TVNFLPlayoffs(season: season)
                case .players:
                    TVNFLLeaders(season: season)
                }
            }
        }
        .task(id: [table.rawValue, "\(season)", "\(nfl.season)"]) {
            if nfl.season == 0 { await nfl.fetchCurrent() }
            await load(table, season)
        }
    }

    private func load(_ table: NFLTable, _ season: Int) async {
        guard nfl.season > 0, season > 0 else { return }
        switch table {
        case .division, .conference: await nfl.fetchStandings(season)
        case .playoffs:
            await nfl.fetchStandings(season)
            await nfl.fetchPlayoffs(season)
        // The players' table asks for its own figure.
        case .players: break
        }
    }

    /// The table to show, and every season since the league took the shape it has: eight divisions of
    /// four, since 2002.
    private func top(_ table: NFLTable, _ season: Int) -> some View {
        HStack(spacing: 30) {
            Picker("Table", selection: Binding(get: { table }, set: { nfl.standingsTable = $0 })) {
                ForEach(NFLTable.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .frame(width: 1000)
            Spacer()
            if nfl.season >= NFLStandings.firstSeason {
                Menu {
                    Picker("Season", selection: Binding(get: { season }, set: { nfl.standingsSeason = $0 })) {
                        ForEach(Array(stride(from: nfl.season, through: NFLStandings.firstSeason, by: -1)), id: \.self) { year in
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
    }

    // MARK: Divisions

    @ViewBuilder private func divisions(_ standings: NFLStandings) -> some View {
        ForEach(standings.conferences) { conference in
            ForEach(conference.divisions) { division in
                TVTable(title: division.name, lead: "Team",
                        columns: ["W", "L", "T", "PCT", "PF", "PA", "DIFF", "HOME", "AWAY", "DIV", "CONF", "STRK"],
                        lines: division.teams.map { line in
                            TVLine(id: line.id, mark: .logo(line.team.logo), title: line.team.shortName ?? line.team.name,
                                   subtitle: TVNFLTablesPage.secured(line.clincher),
                                   values: ["\(line.wins)", "\(line.losses)", "\(line.ties)", line.pct, "\(line.pointsFor)",
                                            "\(line.pointsAgainst)", TVNFL.signed(line.diff), line.home, line.road, line.division,
                                            line.conference, line.streak],
                                   strong: [0, 1], dim: line.clincher == "e", route: nfl.route(.team(line.team.id)))
                        },
                        columnWidth: 100)
                    .tvMargins()
            }
        }
    }

    // MARK: Conferences

    /// The two conferences side by side, by seed: the playoffs take the first seven.
    @ViewBuilder private func conferences(_ standings: NFLStandings) -> some View {
        HStack(alignment: .top, spacing: TVLayout.gap) {
            ForEach(standings.conferences) { conference in
                TVTable(title: conference.name, lead: "Team", columns: ["W-L", "PCT", "DIFF", "DIV", "CONF", "STRK"],
                        lines: conference.seeds.map { line in
                            TVLine(id: line.id, rank: line.seed > 0 ? "\(line.seed)" : "", mark: .logo(line.team.logo),
                                   title: line.team.shortName ?? line.team.name, subtitle: TVNFLTablesPage.secured(line.clincher),
                                   values: [line.record, line.pct, TVNFL.signed(line.diff), line.division, line.conference, line.streak],
                                   strong: [0], dim: line.clincher == "e", route: nfl.route(.team(line.team.id)))
                        },
                        columnWidth: 92)
            }
        }
        .tvMargins()
        TVNFLRules(title: "Playoffs", lines: ["The first seven seeds of each conference: four division winners, then three wild cards."])
            .tvMargins()
    }

    /// What a team has secured, in words, from the letter the standings mark it with.
    static func secured(_ clincher: String) -> String {
        switch clincher {
        case "z": "First seed and a week of rest"
        case "y": "Division won"
        case "x": "In the playoffs"
        case "*": "Home field"
        case "e": "Out of the race"
        default: ""
        }
    }
}

/// The playoffs of a season as a tree: the wild card round, where the best team of each conference rests,
/// the divisional round, the championships and the Super Bowl. Until a game of them has its teams, the
/// tree is what the standings give today, with under it who still chases a place.
struct TVNFLPlayoffs: View {
    let season: Int
    @Environment(NFLModel.self) private var nfl

    var body: some View {
        if let standings = nfl.standings[season], nfl.playoffs[season] != nil || nfl.failedPlayoffs.contains(season) {
            let tree = NFLBracket.tree(rounds: nfl.playoffs[season] ?? [], standings: standings)
            VStack(alignment: .leading, spacing: 16) {
                TVHeading(tree.projected ? "If the season ended today" : "Playoffs",
                          subtitle: standings.conferences.map(\.name).joined(separator: " on top, ") + " below")
                TVBracket(tree: tree, store: nfl)
            }
            if tree.projected { hunt(standings) }
            TVNFLRules(title: "How teams qualify", lines: PlayoffRules.nfl(season: season).lines).tvMargins()
        } else {
            TVLoading(failed: nfl.failedPlayoffs.contains(season) && nfl.failedStandings.contains(season)) {
                await nfl.fetchStandings(season, force: true)
                await nfl.fetchPlayoffs(season, force: true)
            }
        }
    }

    /// The teams outside the seven of each conference that can still get in.
    @ViewBuilder private func hunt(_ standings: NFLStandings) -> some View {
        let chasing = standings.conferences.map { conference in
            (conference: conference, teams: conference.seeds.dropFirst(NFLConference.playoffSpots).filter { $0.clincher != "e" })
        }
        if chasing.contains(where: { !$0.teams.isEmpty }) {
            HStack(alignment: .top, spacing: TVLayout.gap) {
                ForEach(chasing, id: \.conference.id) { half in
                    TVTable(title: "\(half.conference.name) · In the hunt", lead: "Team", columns: ["W-L"],
                            lines: half.teams.isEmpty
                                ? [TVLine(id: "none", title: "No one left")]
                                : half.teams.map { line in
                                    TVLine(id: line.id, rank: "\(line.seed)", mark: .logo(line.team.logo),
                                           title: line.team.shortName ?? line.team.name, values: [line.record],
                                           route: nfl.route(.team(line.team.id)))
                                },
                            columnWidth: 140)
                }
            }
            .tvMargins()
        }
    }
}
