import HoopsKit
import LeagueKit
import NBAKit
import SwiftUI

// MARK: The WNBA

/// The tables of a WNBA season: the league as one table, which is what the playoffs go by, its two
/// conferences, the playoffs as a tree, and the players ranked on a figure.
struct TVWNBATablesPage: View {
    @Environment(WNBAModel.self) private var wnba

    private static let columns = ["W", "L", "PCT", "GB", "HOME", "AWAY", "CONF", "PF", "PA", "DIFF", "L10", "STRK"]
    /// What the letter ESPN sets beside a team says.
    private static let clinchers = ["*": "Best record of the league", "x": "In the playoffs", "e": "Out of the race"]

    var body: some View {
        @Bindable var wnba = wnba
        let table = wnba.table
        TVPage {
            TVHoopsTablesBar(tables: WNBATable.allCases, title: \.rawValue, selection: $wnba.table,
                             season: wnba.statsSeason > 0 ? String(wnba.statsSeason) : "")
            switch table {
            case .league, .conference:
                if let standings = wnba.standings {
                    if table == .league { league(standings) } else { conferences(standings) }
                } else {
                    TVLoading(failed: wnba.failedStandings) { await wnba.fetchStandings(force: true) }
                }
            case .playoffs: playoffs
            case .players: TVHoopsLeaders().environment(wnba as HoopsModel)
            }
        }
        .task(id: table) { await load(table) }
    }

    private func load(_ table: WNBATable) async {
        switch table {
        case .players: await wnba.fetchLeaders(wnba.leaderStat)
        case .playoffs: await wnba.fetchPlayoffs()
        default: await wnba.fetchStandings()
        }
    }

    private func line(_ team: WNBAStanding, rank: Int, gamesBehind: String) -> TVLine {
        TVLine(id: team.id, rank: "\(rank)", mark: .logo(team.team.logo), title: team.team.shortName ?? team.team.name,
               subtitle: TVWNBATablesPage.clinchers[team.clincher] ?? "",
               values: ["\(team.wins)", "\(team.losses)", team.pct, gamesBehind, team.home, team.road, team.inConference,
                        team.pointsFor, team.pointsAgainst, team.diff, team.lastTen, team.streak],
               strong: [0], dim: team.clincher == "e", route: team.team.id.isEmpty ? nil : .wnba(.team(team.team.id)))
    }

    private func table(_ title: String, _ teams: [WNBAStanding], first: WNBAStanding?) -> some View {
        TVTable(title: title, lead: "Team", columns: TVWNBATablesPage.columns,
                lines: teams.enumerated().map { index, team in
                    // In the league's table a team is behind the league's first; in a conference's, its own.
                    line(team, rank: first == nil ? index + 1 : team.seed,
                         gamesBehind: first == nil ? team.gamesBehind : WNBAStandingsView.behind(team, first))
                },
                columnWidth: 100)
            .tvMargins()
    }

    /// The league as one table, cut in two after the eighth: the last team the playoffs take.
    @ViewBuilder private func league(_ standings: WNBAStandings) -> some View {
        let first = standings.league.first
        let through = standings.league.filter { $0.seed <= WNBAStandings.playoffTeams }
        let out = standings.league.filter { $0.seed > WNBAStandings.playoffTeams }
        TVHeading("WNBA", subtitle: "The playoffs take the eight best records, whatever the conference")
        table("Playoff places", through, first: first)
        if !out.isEmpty { table("Outside the playoffs", out, first: first) }
    }

    @ViewBuilder private func conferences(_ standings: WNBAStandings) -> some View {
        ForEach(standings.conferences) { conference in
            table(conference.name, conference.teams, first: nil)
        }
    }

    /// The playoffs as a tree. Until a game of them is scheduled, the tree is what the standings give.
    @ViewBuilder private var playoffs: some View {
        if let standings = wnba.standings, let games = wnba.playoffGames, standings.league.count >= WNBAStandings.playoffTeams {
            let tree = WNBABracket.tree(standings: standings, games: games)
            TVHeading("\(String(wnba.statsSeason)) Playoffs", subtitle: tree.projected ? "If the season ended today" : "")
            TVBracket(tree: tree, store: wnba)
            TVHoopsRules(lines: PlayoffRules.wnba.lines)
        } else {
            TVLoading(failed: wnba.failedPlayoffs || wnba.failedStandings) { await wnba.fetchPlayoffs(force: true) }
        }
    }
}

// MARK: College basketball

/// The tables of a college basketball season: the polls, a conference, the NCAA tournament, and the
/// players ranked on a figure.
struct TVCollegeHoopsTablesPage: View {
    @Environment(CollegeHoopsModel.self) private var cbb

    /// The tournament while it is played, from the middle of March; the polls the rest of the year.
    private var table: CollegeHoopsTable {
        cbb.table ?? (cbb.season > 0 && DailyStore.today >= "\(cbb.season)0315" && DailyStore.today <= "\(cbb.season)0410" ? .bracket : .rankings)
    }

    var body: some View {
        let table = table
        TVPage {
            TVHoopsTablesBar(tables: CollegeHoopsTable.allCases, title: \.rawValue,
                             selection: Binding(get: { table }, set: { cbb.table = $0 }),
                             season: cbb.season > 0 ? Season.label(cbb.season) : "")
            if let board = cbb.college {
                switch table {
                case .rankings: TVHoopsPolls(board: board, store: cbb)
                case .conference: TVHoopsConference(board: board, store: cbb)
                case .bracket: TVHoopsTournament()
                case .players: TVHoopsLeaders().environment(cbb as HoopsModel)
                }
            }
        }
        .task(id: table) { await load(table) }
    }

    private func load(_ table: CollegeHoopsTable) async {
        guard let board = cbb.college else { return }
        switch table {
        case .rankings: await board.fetchPolls()
        case .conference:
            await board.fetchConferences()
            await board.fetchPolls()
        case .bracket: await cbb.fetchTournament()
        case .players: await cbb.fetchLeaders(cbb.leaderStat)
        }
    }
}

/// The polls of college basketball: the one picked among the writers' and the coaches', its 25 teams
/// with the places each won or lost in a week, and who else got votes.
struct TVHoopsPolls: View {
    let board: CollegeBoard
    let store: LeagueStore

    var body: some View {
        if let poll = board.poll {
            TVHeading(title: poll.name, subtitle: poll.week) {
                if board.readable.count > 1 {
                    Picker("Poll", selection: Binding(get: { poll.kind }, set: { board.pollKind = $0 })) {
                        ForEach(board.readable) { Text($0.title).tag($0.kind) }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 280 * CGFloat(min(board.readable.count, 3)))
                }
            }
            .focusSection()
            TVTable(lead: "Team", columns: ["Trend", "Points", "Record"],
                    lines: poll.ranks.map { line in
                        TVLine(id: line.id, rank: "\(line.rank)", mark: .logo(line.team.logo),
                               title: (line.team.shortName ?? line.team.name) + (store.favoriteTeams.contains(line.team.id) ? " ★" : ""),
                               subtitle: line.firstPlaceVotes > 0 ? "\(line.firstPlaceVotes) first-place \(line.firstPlaceVotes == 1 ? "vote" : "votes")" : "",
                               values: [TVHoopsPolls.trend(line), line.points > 0 ? "\(line.points)" : "", line.record], strong: [2],
                               route: store.route(team: line.team.id))
                    },
                    columnWidth: 180)
                .tvMargins()
            if !poll.others.isEmpty {
                TVBlock {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("ALSO RECEIVING VOTES").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        Text(poll.others.map { "\($0.team.shortName ?? $0.team.name) \($0.points)" }.joined(separator: " · "))
                            .font(.callout).monospacedDigit().fixedSize(horizontal: false, vertical: true)
                    }
                }
                .tvMargins()
            }
        } else {
            TVLoading(failed: board.failedPolls) { await board.fetchPolls(force: true) }
        }
    }

    /// The places a team won or lost since the poll before: an arrow and how many, "NEW" for a team that
    /// comes in, a dash for one that stays.
    static func trend(_ line: PollRank) -> String {
        guard let moved = line.moved else { return "NEW" }
        return moved == 0 ? "–" : moved > 0 ? "▲ \(moved)" : "▼ \(-moved)"
    }
}

/// The standings of a conference of college basketball, picked in a menu: its teams by their record
/// against one another, with their record against everyone.
struct TVHoopsConference: View {
    let board: CollegeBoard
    let store: LeagueStore

    var body: some View {
        if let table = board.conference(favorites: store.favoriteTeams) {
            TVHeading(title: table.name, subtitle: "\(table.teams.count) teams, by their record in the conference") {
                Menu {
                    Picker("Conference", selection: Binding(get: { table.id }, set: { board.conferenceID = $0 })) {
                        ForEach(board.conferences) { Text($0.short).tag($0.id) }
                    }
                } label: {
                    Label(table.short, systemImage: "chevron.up.chevron.down")
                }
            }
            .focusSection()
            TVTable(lead: "Team", columns: ["CONF", "ALL", "HOME", "AWAY", "TOP 25", "STRK"],
                    lines: table.teams.enumerated().map { index, line in
                        TVLine(id: line.id, rank: "\(index + 1)", mark: .logo(line.team.logo), title: line.team.shortName ?? line.team.name,
                               subtitle: rank(line.team.id),
                               values: [line.conference, line.overall, line.home, line.away, line.ranked, line.streak], strong: [0],
                               route: store.route(team: line.team.id))
                    },
                    columnWidth: 150)
                .tvMargins()
        } else {
            TVLoading(failed: board.failedConferences) { await board.fetchConferences(force: true) }
        }
    }

    /// "#4 in the AP Top 25", for a team the poll on screen ranks.
    private func rank(_ team: String) -> String {
        guard let poll = board.poll, let line = poll.ranks.first(where: { $0.team.id == team }) else { return "" }
        return "#\(line.rank) in the \(poll.title)"
    }
}

/// The NCAA tournament, a part at a time: the First Four, each of its four regions as a tree of four
/// rounds, and the Final Four. Until this season's teams are named, last season's tournament.
struct TVHoopsTournament: View {
    @Environment(CollegeHoopsModel.self) private var cbb

    private static let firstFour = "First Four"
    private static let finalFour = "Final Four"

    var body: some View {
        if let tournament = cbb.tournament {
            if tournament.isEmpty {
                ContentUnavailableView("No bracket yet", systemImage: "trophy",
                                       description: Text("The 68 teams are named on Selection Sunday, in the middle of March."))
                    .frame(maxWidth: .infinity, minHeight: 500)
            } else {
                let regions = tournament.regions.map(\.name)
                let parts = (tournament.firstFour.isEmpty ? [] : [TVHoopsTournament.firstFour]) + regions + [TVHoopsTournament.finalFour]
                // The Final Four once it has its teams, a region until then.
                let fallback = tournament.finalFour.isEmpty ? regions.first ?? TVHoopsTournament.finalFour : TVHoopsTournament.finalFour
                let part = cbb.region.flatMap { parts.contains($0) ? $0 : nil } ?? fallback
                TVHeading("\(String(cbb.tournamentSeason)) NCAA Tournament",
                          subtitle: cbb.tournamentSeason < cbb.season ? "Last season's: this season's teams are named in the middle of March." : "")
                Picker("Part", selection: Binding(get: { part }, set: { cbb.region = $0 })) {
                    ForEach(parts, id: \.self) { Text($0).tag($0) }
                }
                .pickerStyle(.segmented)
                .frame(width: min(1600, 260 * CGFloat(parts.count)))
                .frame(maxWidth: .infinity)
                .focusSection()
                if part == TVHoopsTournament.finalFour {
                    TVBracket(tree: tournament.finalFour, store: cbb).id(part)
                } else if part == TVHoopsTournament.firstFour {
                    TVBracket(tree: PlayoffTree(rounds: [PlayoffRound(title: TVHoopsTournament.firstFour, slots: tournament.firstFour)]), store: cbb)
                        .id(part)
                } else if let region = tournament.regions.first(where: { $0.name == part }) {
                    TVBracket(tree: region.tree, store: cbb).id(part)
                }
                TVHoopsRules(lines: PlayoffRules.marchMadness.lines)
            }
        } else {
            TVLoading(failed: cbb.failedTournament) { await cbb.fetchTournament(force: true) }
        }
    }
}
