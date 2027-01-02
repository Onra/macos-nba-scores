import LeagueKit
import NBAKit
import NFLKit
import SwiftUI

/// The tables of a college football season: the polls, a conference, the twelve-team playoff, and the
/// players ranked on a figure. The model in the environment is college football's.
struct CollegeFootballStandingsView: View {
    @Environment(NFLModel.self) private var nfl
    @Environment(AppModel.self) private var model

    private var cfb: CollegeFootballModel? { nfl as? CollegeFootballModel }
    /// The playoff once the postseason has started, the polls the rest of the year.
    private var table: CollegeFootballTable { cfb?.table ?? (nfl.week(nfl.currentWeek)?.type == 3 ? .playoff : .rankings) }

    var body: some View {
        let table = table
        ScrollView {
            VStack(spacing: 18) {
                Picker("Table", selection: Binding(get: { table }, set: { cfb?.table = $0 })) {
                    ForEach(CollegeFootballTable.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .padding(.horizontal, Theme.margin)
                if nfl.season == 0 {
                    LoadingView(failed: !nfl.failedWeeks.isEmpty) { await nfl.fetchCurrent() }
                } else if let board = nfl.college {
                    switch table {
                    case .rankings: PollsView(board: board, store: nfl).padding(.horizontal, Theme.margin)
                    case .conference: ConferenceStandingsView(board: board, store: nfl).padding(.horizontal, Theme.margin)
                    case .playoff: playoff
                    case .players: NFLLeadersView(season: nfl.season)
                    }
                }
            }
            .padding(.bottom, 24)
        }
        .background(Theme.page)
        .navigationTitle("Standings")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Text(nfl.season > 0 ? String(nfl.season) : "").font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(.secondary)
            }
            #if !os(tvOS)
            ToolbarSpacer(.fixed, placement: .topBarTrailing)
            #endif
            ToolbarItem(placement: .topBarTrailing) { SportMenu() }
        }
        .refreshable { await load(table, force: true) }
        .task(id: "\(table.rawValue) \(nfl.season)") { await load(table) }
    }

    private func load(_ table: CollegeFootballTable, force: Bool = false) async {
        guard nfl.season > 0, let board = nfl.college else { return }
        switch table {
        case .rankings: await board.fetchPolls(force: force)
        case .conference:
            await board.fetchConferences(force: force)
            await board.fetchPolls()
        case .playoff: await nfl.fetchPlayoffs(nfl.season, force: force)
        case .players: await nfl.fetchLeaders(nfl.leaderStat, season: nfl.season, force: force)
        }
    }

    @ViewBuilder private var playoff: some View {
        if let tree = cfb?.playoff {
            if tree.isEmpty {
                ContentUnavailableView("No playoff yet", systemImage: "trophy",
                                       description: Text("The committee names its twelve teams in December, after the conference championships."))
                    .padding(.top, 30)
            } else {
                VStack(spacing: 14) {
                    PlayoffTreeView(tree: tree, halves: []).environment(nfl as LeagueStore)
                    PlayoffRules.cfp
                }
            }
        } else {
            LoadingView(failed: nfl.failedWeeks.contains(cfb?.postseason ?? "")) { await nfl.fetchPlayoffs(nfl.season, force: true) }
                .padding(.horizontal, Theme.margin)
        }
    }
}

extension PlayoffRules {
    /// College football's playoff, twelve teams since the 2024 season.
    static let cfp = PlayoffRules(lines: [
        "12 teams, picked and seeded by a committee: the five best conference champions and the seven best other teams.",
        "The first four rest in the first round. The 5th to the 12th play it, at the better seed's stadium.",
        "The quarterfinals and the semifinals are played in the great bowls, the championship on a neutral field.",
        "The tree is fixed: teams are not seeded again after a round.",
    ])
}
