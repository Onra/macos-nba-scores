import LeagueKit
import NBAKit
import SwiftUI

/// Under the strip of the weeks or of the days of a college league: which games the scores list.
struct CollegeFilterMenu: View {
    let board: CollegeBoard

    var body: some View {
        HStack {
            Menu {
                Picker("Games", selection: Binding(get: { board.filter }, set: { board.filter = $0 })) {
                    Text("Top 25").tag(CollegeFilter.top25)
                    Text(board.everyoneTitle).tag(CollegeFilter.everyone)
                }
                if !board.conferences.isEmpty {
                    Picker("Conference", selection: Binding(get: { board.filter }, set: { board.filter = $0 })) {
                        ForEach(board.conferences) { Text($0.short).tag(CollegeFilter.conference($0.id)) }
                    }
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "line.3.horizontal.decrease").font(.caption.weight(.bold))
                    Text(board.title(board.filter)).font(.subheadline.weight(.semibold))
                    Image(systemName: "chevron.down").font(.caption2.weight(.bold)).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Theme.card, in: .capsule)
                .contentShape(.capsule)
            }
            Spacer()
            Text("and your teams").font(.caption).foregroundStyle(.tertiary)
        }
        .padding(.horizontal, Theme.margin)
        .padding(.bottom, 6)
        .sensoryFeedback(.selection, trigger: board.filter)
        .task { await board.fetchConferences() }
        .accessibilityLabel("Games shown: \(board.title(board.filter))")
    }
}

/// The polls of a college league: the one picked among the writers', the coaches' and the committee's,
/// its 25 teams with the places each won or lost in a week, and who else got votes.
struct PollsView: View {
    let board: CollegeBoard
    let store: LeagueStore
    @Environment(\.pane) private var pane

    var body: some View {
        if let poll = board.poll {
            VStack(spacing: 12) {
                if board.readable.count > 1 {
                    Picker("Poll", selection: Binding(get: { poll.kind }, set: { board.pollKind = $0 })) {
                        ForEach(board.readable) { Text($0.title).tag($0.kind) }
                    }
                    .pickerStyle(.segmented)
                .labelsHidden()
                }
                HStack {
                    Caption(poll.name)
                    Spacer()
                    Text(poll.week).font(.caption).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 4)
                Rows(poll.ranks) { line in
                    PaneLink(value: store.route(team: line.team.id)) {
                        HStack(spacing: 10) {
                            Text("\(line.rank)")
                                .font(.subheadline.weight(.semibold))
                                .monospacedDigit()
                                .foregroundStyle(line.rank <= 4 ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                                .frame(width: 22, alignment: .trailing)
                            Logo(url: line.team.logo, size: 28)
                            VStack(alignment: .leading, spacing: 1) {
                                HStack(spacing: 5) {
                                    Text(line.team.shortName ?? line.team.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                                    if store.favoriteTeams.contains(line.team.id) {
                                        Image(systemName: "star.fill").font(.system(size: 10)).foregroundStyle(.yellow)
                                    }
                                }
                                if line.points > 0 {
                                    Text(line.firstPlaceVotes > 0 ? "\(line.points) pts · \(line.firstPlaceVotes) first" : "\(line.points) pts")
                                        .font(.caption).monospacedDigit().foregroundStyle(.secondary)
                                }
                            }
                            Spacer(minLength: 4)
                            Movement(line: line)
                            Text(line.record).font(.subheadline).monospacedDigit().foregroundStyle(.secondary).frame(minWidth: 40, alignment: .trailing)
                        }
                        .padding(.vertical, 8)
                        .contentShape(.rect)
                        .listRowMark(pane?.selected == store.route(team: line.team.id))
                    }
                    .buttonStyle(.plain)
                }
                .modifier(InsetCard())
                if !poll.others.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Caption("Also receiving votes")
                        Text(poll.others.map { "\($0.team.shortName ?? $0.team.name) \($0.points)" }.joined(separator: " · "))
                            .font(.caption).monospacedDigit().foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 4)
                }
            }
        } else {
            LoadingView(failed: board.failedPolls) { await board.fetchPolls(force: true) }
        }
    }

    /// The places a team won or lost since the poll before: an arrow and how many, "NEW" for a team that
    /// comes in, nothing for one that stays.
    private struct Movement: View {
        let line: PollRank

        var body: some View {
            if let moved = line.moved {
                if moved != 0 {
                    HStack(spacing: 2) {
                        Image(systemName: moved > 0 ? "arrowtriangle.up.fill" : "arrowtriangle.down.fill").font(.system(size: 7))
                        Text("\(abs(moved))").font(.caption2.weight(.semibold)).monospacedDigit()
                    }
                    .foregroundStyle(moved > 0 ? Color.green : Color.red.opacity(0.8))
                }
            } else {
                Text("NEW").font(.system(size: 9, weight: .bold)).foregroundStyle(.tint)
            }
        }
    }
}

/// The standings of a conference of a college league, picked in a menu: its teams by their record
/// against one another, with their record against everyone.
struct ConferenceStandingsView: View {
    let board: CollegeBoard
    let store: LeagueStore
    /// Football counts the points scored and conceded; basketball's are too many to say much.
    var points = true

    private var columns: [String] { ["CONF", "ALL"] + (points ? ["PF", "PA", "DIFF"] : []) + ["HOME", "AWAY", "TOP 25", "STRK"] }
    private var widths: [CGFloat] { [52, 56] + (points ? [44, 44, 50] : []) + [50, 50, 56, 48] }

    var body: some View {
        if let table = board.conference(favorites: store.favoriteTeams) {
            VStack(spacing: 12) {
                HStack {
                    Menu {
                        Picker("Conference", selection: Binding(get: { table.id }, set: { board.conferenceID = $0 })) {
                            ForEach(board.conferences) { Text($0.short).tag($0.id) }
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Text(table.name).font(.title3.weight(.bold)).lineLimit(1).minimumScaleFactor(0.7)
                            Image(systemName: "chevron.down").font(.caption.weight(.bold)).foregroundStyle(.secondary)
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    Spacer()
                }
                .padding(.horizontal, 4)
                StatTable(columns: columns, widths: widths, leadWidth: 176, rowHeight: 42, rows: rows(table)) { line in
                    HStack(spacing: 8) {
                        Text("\((table.teams.firstIndex(of: line) ?? 0) + 1)")
                            .font(.footnote)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .frame(width: 18, alignment: .trailing)
                        Logo(url: line.team.logo, size: 26)
                        Text(line.team.shortName ?? line.team.name).font(.subheadline.weight(.medium)).lineLimit(1)
                        if let rank = rank(line.team.id) {
                            Text("\(rank)").font(.caption2.weight(.bold)).monospacedDigit().foregroundStyle(.tint)
                        }
                    }
                }
                .padding(.vertical, 6)
                .background(Theme.card, in: .rect(cornerRadius: Theme.cardRadius))
                .clipShape(.rect(cornerRadius: Theme.cardRadius))
                if board.poll != nil {
                    Text("The number beside a team is its rank in the \(board.poll?.title ?? "poll").")
                        .font(.caption).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 4)
                }
            }
        } else {
            LoadingView(failed: board.failedConferences) { await board.fetchConferences(force: true) }
        }
    }

    private func rank(_ team: String) -> Int? {
        board.poll?.ranks.first { $0.team.id == team }?.rank
    }

    private func rows(_ table: ConferenceTable) -> [StatRow<ConferenceLine>] {
        [.header(table.short)] + table.teams.map { line in
            let figures = points ? [StatCell("\(line.pointsFor)"), StatCell("\(line.pointsAgainst)"), StatCell(line.diff > 0 ? "+\(line.diff)" : "\(line.diff)")] : []
            return StatRow(id: line.id, item: line,
                           cells: [StatCell(line.conference, bold: true), StatCell(line.overall)] + figures
                               + [StatCell(line.home), StatCell(line.away), StatCell(line.ranked), StatCell(line.streak)],
                           route: store.route(team: line.team.id))
        }
    }
}
