import CollegeKit
import LeagueKit
import NBAKit
import SwiftUI

/// The tables of a college basketball season: the polls, a conference, the NCAA tournament, and the
/// players ranked on a figure.
struct CollegeHoopsStandingsView: View {
    @Environment(CollegeHoopsModel.self) private var cbb

    /// The tournament while it is played, from the middle of March; the polls the rest of the year.
    private var table: CollegeHoopsTable {
        cbb.table ?? (cbb.season > 0 && DailyStore.today >= "\(cbb.season)0315" && DailyStore.today <= "\(cbb.season)0410" ? .bracket : .rankings)
    }

    var body: some View {
        let table = table
        ScrollView {
            VStack(spacing: 18) {
                Picker("Table", selection: Binding(get: { table }, set: { cbb.table = $0 })) {
                    ForEach(CollegeHoopsTable.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, Theme.margin)
                if let board = cbb.college {
                    switch table {
                    case .rankings: PollsView(board: board, store: cbb).padding(.horizontal, Theme.margin)
                    case .conference: ConferenceStandingsView(board: board, store: cbb, points: false).padding(.horizontal, Theme.margin)
                    case .bracket: CollegeHoopsBracketView()
                    case .players: CollegeHoopsLeadersView()
                    }
                }
            }
            .padding(.bottom, 24)
        }
        .background(Theme.page)
        .navigationTitle("Standings")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Text(cbb.season > 0 ? Season.label(cbb.season) : "").font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(.secondary)
            }
            ToolbarSpacer(.fixed, placement: .topBarTrailing)
            ToolbarItem(placement: .topBarTrailing) { SportMenu() }
        }
        .refreshable { await load(table, force: true) }
        .task(id: table) { await load(table) }
    }

    private func load(_ table: CollegeHoopsTable, force: Bool = false) async {
        guard let board = cbb.college else { return }
        switch table {
        case .rankings: await board.fetchPolls(force: force)
        case .conference:
            await board.fetchConferences(force: force)
            await board.fetchPolls()
        case .bracket: await cbb.fetchTournament(force: force)
        case .players: await cbb.fetchLeaders(cbb.leaderStat, force: force)
        }
    }
}

/// The NCAA tournament, a part at a time: each of its four regions as a tree of four rounds, and the
/// Final Four. Until this season's teams are named, last season's tournament.
struct CollegeHoopsBracketView: View {
    @Environment(CollegeHoopsModel.self) private var cbb

    private static let finalFour = "Final Four"

    var body: some View {
        if let tournament = cbb.tournament {
            if tournament.isEmpty {
                ContentUnavailableView("No bracket yet", systemImage: "trophy",
                                       description: Text("The 68 teams are named on Selection Sunday, in the middle of March."))
                    .padding(.top, 30)
            } else {
                let parts = tournament.regions.map(\.name) + [CollegeHoopsBracketView.finalFour]
                // The Final Four once it has its teams, a region until then.
                let fallback = tournament.finalFour.isEmpty ? parts[0] : CollegeHoopsBracketView.finalFour
                let part = parts.contains(cbb.region ?? "") ? cbb.region ?? fallback : fallback
                VStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(String(cbb.tournamentSeason)) NCAA Tournament").font(.title3.weight(.bold))
                        if cbb.tournamentSeason < cbb.season {
                            Text("Last season's: this season's teams are named in the middle of March.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, Theme.margin + 4)
                    ScrollView(.horizontal) {
                        HStack(spacing: 6) {
                            ForEach(parts, id: \.self) { name in
                                Button { withAnimation(.snappy) { cbb.region = name } } label: {
                                    Text(name)
                                        .font(.footnote.weight(name == part ? .semibold : .regular))
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 7)
                                        .background(name == part ? AnyShapeStyle(.tint.opacity(0.16)) : AnyShapeStyle(Theme.card), in: .capsule)
                                        .foregroundStyle(name == part ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, Theme.margin)
                    }
                    .scrollIndicators(.hidden)
                    if part == CollegeHoopsBracketView.finalFour {
                        PlayoffTreeView(tree: tournament.finalFour, halves: []).environment(cbb as LeagueStore).id(part)
                    } else if let region = tournament.regions.first(where: { $0.name == part }) {
                        PlayoffTreeView(tree: region.tree, halves: []).environment(cbb as LeagueStore).id(part)
                    }
                    PlayoffRules.marchMadness
                }
                .sensoryFeedback(.selection, trigger: part)
            }
        } else {
            LoadingView(failed: cbb.failedTournament) { await cbb.fetchTournament(force: true) }
                .padding(.horizontal, Theme.margin)
        }
    }
}

extension PlayoffRules {
    static let marchMadness = PlayoffRules(lines: [
        "68 teams: the 31 conference champions, and 37 teams picked by a committee, which seeds them all.",
        "Eight of them play the First Four for the last four places among the 64.",
        "Four regions of 16, seeded 1 to 16: the 1 plays the 16, the 2 the 15, and so on. One game a round, the loser is out.",
        "The four regions' champions meet in the Final Four.",
    ])
}

/// The players of Division I ranked on a figure: the figures side by side on top, the best 25 under them.
struct CollegeHoopsLeadersView: View {
    @Environment(CollegeHoopsModel.self) private var cbb

    var body: some View {
        let stat = cbb.leaderStat
        VStack(spacing: 14) {
            ScrollViewReader { proxy in
                ScrollView(.horizontal) {
                    HStack(spacing: 6) {
                        ForEach(HoopsLibrary.leaderStats, id: \.self) { option in
                            Button {
                                withAnimation(.snappy) { cbb.leaderStat = option }
                            } label: {
                                Text(option.title)
                                    .font(.footnote.weight(option == stat ? .semibold : .regular))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background(option == stat ? AnyShapeStyle(.tint.opacity(0.16)) : AnyShapeStyle(Theme.card), in: .capsule)
                                    .foregroundStyle(option == stat ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                            }
                            .buttonStyle(.plain)
                            .id(option)
                        }
                    }
                    .padding(.horizontal, Theme.margin)
                }
                .scrollIndicators(.hidden)
                .onAppear { proxy.scrollTo(stat, anchor: .center) }
            }
            Group {
                if let leaders = cbb.leaders[stat] {
                    Rows(leaders) { leader in
                        LeaderRow(leader: leader, unit: stat.unit, route: .cbb(.player(leader.athlete)))
                    }
                    .modifier(InsetCard())
                } else {
                    LoadingView(failed: cbb.failedLeaders.contains(stat)) { await cbb.fetchLeaders(stat, force: true) }
                }
            }
            .padding(.horizontal, Theme.margin)
        }
        .sensoryFeedback(.selection, trigger: stat)
        .task(id: stat) { await cbb.fetchLeaders(stat) }
    }
}
