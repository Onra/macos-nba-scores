import LeagueKit
import NBAKit
import NFLKit
import SwiftUI

/// The tables of a college football season: the polls, a conference, the twelve-team playoff, and the
/// players ranked on a figure. The model in the environment is college football's.
struct TVCollegeFootballTablesPage: View {
    @Environment(NFLModel.self) private var nfl
    @Environment(AppModel.self) private var model

    private var cfb: CollegeFootballModel? { nfl as? CollegeFootballModel }
    /// The playoff once the postseason has started, the polls the rest of the year.
    private var table: CollegeFootballTable { cfb?.table ?? (nfl.week(nfl.currentWeek)?.type == 3 ? .playoff : .rankings) }

    var body: some View {
        let table = table
        TVPage {
            top(table)
            if nfl.season == 0 {
                TVLoading(failed: !nfl.failedWeeks.isEmpty) { await nfl.fetchCurrent() }
            } else if let board = nfl.college {
                switch table {
                case .rankings: TVCollegePolls(board: board, store: nfl)
                case .conference: TVCollegeFootballConference(board: board, store: nfl)
                case .playoff: playoff
                case .players: TVNFLLeaders(season: nfl.season)
                }
            }
        }
        .task(id: "\(table.rawValue) \(nfl.season)") {
            if nfl.season == 0 { await nfl.fetchCurrent() }
            await load(table)
        }
    }

    private func load(_ table: CollegeFootballTable, force: Bool = false) async {
        guard nfl.season > 0, let board = nfl.college else { return }
        switch table {
        case .rankings: await board.fetchPolls(force: force)
        case .conference:
            await board.fetchConferences(force: force)
            await board.fetchPolls()
        case .playoff: await nfl.fetchPlayoffs(nfl.season, force: force)
        // The players' table asks for its own figure.
        case .players: break
        }
    }

    /// The table to show, and the season it is of: the colleges' tables are those of the season being played.
    private func top(_ table: CollegeFootballTable) -> some View {
        HStack(spacing: 30) {
            Picker("Table", selection: Binding(get: { table }, set: { cfb?.table = $0 })) {
                ForEach(CollegeFootballTable.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .frame(width: 1000)
            Spacer()
            if nfl.season > 0 {
                Text("\(String(nfl.season)) season").font(.headline).monospacedDigit().foregroundStyle(.secondary)
            }
        }
        .tvMargins()
        .padding(.top, 40)
        .focusSection()
    }

    @ViewBuilder private var playoff: some View {
        if let tree = cfb?.playoff {
            if tree.isEmpty {
                TVNFLRules(title: "No playoff yet",
                           lines: ["The committee names its twelve teams in December, after the conference championships."])
                    .tvMargins()
            } else {
                VStack(alignment: .leading, spacing: 16) {
                    TVHeading("College Football Playoff")
                    TVBracket(tree: tree, store: nfl)
                }
            }
            TVNFLRules(title: "How teams qualify", lines: PlayoffRules.cfp.lines).tvMargins()
        } else {
            TVLoading(failed: nfl.failedWeeks.contains(cfb?.postseason ?? "")) { await nfl.fetchPlayoffs(nfl.season, force: true) }
        }
    }
}

/// The polls of a college league: the one picked among the writers', the coaches' and the committee's,
/// its 25 teams with the places each won or lost in a week, and who else got votes.
struct TVCollegePolls: View {
    let board: CollegeBoard
    let store: LeagueStore

    var body: some View {
        if let poll = board.poll {
            VStack(alignment: .leading, spacing: 20) {
                TVHeading(title: poll.name, subtitle: poll.week) {
                    if board.readable.count > 1 {
                        Picker("Poll", selection: Binding(get: { poll.kind }, set: { board.pollKind = $0 })) {
                            ForEach(board.readable) { Text($0.title).tag($0.kind) }
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 700)
                    }
                }
                .focusSection()
                TVTable(lead: "Team", columns: ["Record", "Points", "1st", "Move"], lines: poll.ranks.map(line), columnWidth: 150)
                    .tvMargins()
                if !poll.others.isEmpty {
                    TVNFLRules(title: "Also receiving votes",
                               lines: [poll.others.map { "\($0.team.shortName ?? $0.team.name) \($0.points)" }.joined(separator: " · ")])
                        .tvMargins()
                }
            }
        } else {
            TVLoading(failed: board.failedPolls) { await board.fetchPolls(force: true) }
        }
    }

    private func line(_ rank: PollRank) -> TVLine {
        let name = rank.team.shortName ?? rank.team.name
        return TVLine(id: rank.id, rank: "\(rank.rank)", mark: .logo(rank.team.logo),
                      title: store.favoriteTeams.contains(rank.team.id) ? "\(name) ★" : name,
                      values: [rank.record, rank.points > 0 ? "\(rank.points)" : "", rank.firstPlaceVotes > 0 ? "\(rank.firstPlaceVotes)" : "",
                               TVCollegePolls.movement(rank)],
                      strong: [0], route: store.route(team: rank.team.id))
    }

    /// The places a team won or lost since the poll before: "▲ 2", "▼ 3", "NEW" for a team that comes
    /// in, nothing for one that stays.
    static func movement(_ rank: PollRank) -> String {
        guard let moved = rank.moved else { return "NEW" }
        return moved == 0 ? "" : "\(moved > 0 ? "▲" : "▼") \(abs(moved))"
    }
}

/// The standings of a conference of college football, picked in a menu: its teams by their record
/// against one another, with their record against everyone.
struct TVCollegeFootballConference: View {
    let board: CollegeBoard
    let store: LeagueStore

    var body: some View {
        if let table = board.conference(favorites: store.favoriteTeams) {
            VStack(alignment: .leading, spacing: 20) {
                TVHeading(title: table.name, subtitle: board.poll.map { "Under a team's name, its rank in the \($0.title)" } ?? "") {
                    Menu {
                        Picker("Conference", selection: Binding(get: { table.id }, set: { board.conferenceID = $0 })) {
                            ForEach(board.conferences) { Text($0.short).tag($0.id) }
                        }
                    } label: {
                        Label(table.short, systemImage: "chevron.up.chevron.down")
                    }
                }
                .focusSection()
                TVTable(lead: "Team", columns: ["CONF", "ALL", "PF", "PA", "DIFF", "HOME", "AWAY", "TOP 25", "STRK"],
                        lines: table.teams.enumerated().map { index, line in
                            TVLine(id: line.id, rank: "\(index + 1)", mark: .logo(line.team.logo),
                                   title: line.team.shortName ?? line.team.name,
                                   subtitle: rank(line.team.id).map { "No. \($0)" } ?? "",
                                   values: [line.conference, line.overall, "\(line.pointsFor)", "\(line.pointsAgainst)",
                                            TVNFL.signed(line.diff), line.home, line.away, line.ranked, line.streak],
                                   strong: [0], route: store.route(team: line.team.id))
                        },
                        columnWidth: 120)
                    .tvMargins()
            }
        } else {
            TVLoading(failed: board.failedConferences) { await board.fetchConferences(force: true) }
        }
    }

    private func rank(_ team: String) -> Int? {
        board.poll?.ranks.first { $0.team.id == team }?.rank
    }
}
