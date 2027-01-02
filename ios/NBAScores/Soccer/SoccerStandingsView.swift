import LeagueKit
import NBAKit
import SoccerKit
import SwiftUI

/// The tables of a season of the Champions League: the league phase as one table of 36 clubs, the
/// knockout rounds tie by tie, and the scorers.
struct SoccerStandingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(SoccerModel.self) private var ucl

    static let columns = ["PTS", "P", "W", "D", "L", "GF", "GA", "GD"]
    static let widths: [CGFloat] = [40, 30, 30, 30, 30, 34, 34, 40]

    var body: some View {
        @Bindable var ucl = ucl
        let table = ucl.table
        let season = ucl.shownSeason
        ScrollView {
            VStack(spacing: 18) {
                Picker("Table", selection: $ucl.table) {
                    ForEach(SoccerTable.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .padding(.horizontal, Theme.margin)
                switch table {
                case .league: league(season).padding(.horizontal, Theme.margin)
                case .knockout: knockout(season).padding(.horizontal, Theme.margin)
                case .scorers: scorers(season)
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
        .task(id: [table.rawValue, "\(season)", ucl.scorerStat.rawValue]) { await load(table, season) }
    }

    private func load(_ table: SoccerTable, _ season: Int, force: Bool = false) async {
        if season == 0 {
            await ucl.fetchCurrent()
            return
        }
        switch table {
        case .league: await ucl.fetchTable(season, force: force)
        case .knockout: await ucl.fetchSeason(season, force: force)
        case .scorers: await ucl.fetchScorers(ucl.scorerStat, season, force: force)
        }
    }

    /// Every season since the league phase replaced the groups.
    private var seasonMenu: some View {
        let season = ucl.shownSeason
        return Menu {
            if ucl.season >= SoccerModel.firstSeason {
                Picker("Season", selection: Binding(get: { season }, set: { ucl.tableSeason = $0 == ucl.season ? nil : $0 })) {
                    ForEach(Array(stride(from: ucl.season, through: SoccerModel.firstSeason, by: -1)), id: \.self) { year in
                        Text(SoccerModel.label(year)).tag(year)
                    }
                }
            }
        } label: {
            Text(season > 0 ? SoccerModel.label(season) : "Season").font(.subheadline.weight(.semibold)).monospacedDigit()
        }
    }

    // MARK: League phase

    @ViewBuilder private func league(_ season: Int) -> some View {
        if let lines = ucl.tables[season] {
            let rows: [StatRow<TableLine>] = [.header("League phase")] + lines.map { line in
                StatRow(id: line.id, item: line,
                        cells: [StatCell("\(line.points)", bold: true), StatCell("\(line.played)"), StatCell("\(line.wins)"),
                                StatCell("\(line.draws)"), StatCell("\(line.losses)"), StatCell("\(line.goalsFor)"),
                                StatCell("\(line.goalsAgainst)"), StatCell(line.difference)],
                        route: .ucl(.team(line.team.id)),
                        cut: line.rank == SoccerKit.Table.direct ? .green : line.rank == SoccerKit.Table.through ? .orange : nil)
            }
            StatTable(columns: SoccerStandingsView.columns, widths: SoccerStandingsView.widths, leadWidth: 176, rowHeight: 42, rows: rows) { line in
                HStack(spacing: 8) {
                    Text("\(line.rank)").font(.footnote).monospacedDigit().foregroundStyle(.secondary).frame(width: 20, alignment: .trailing)
                    Logo(url: line.team.logo, size: 26)
                    Text(line.team.shortName ?? line.team.name).font(.subheadline.weight(.medium)).lineLimit(1)
                        .foregroundStyle(line.zone == .out ? .secondary : .primary)
                    if model.isFavorite(team: line.team.id) {
                        Image(systemName: "star.fill").font(.system(size: 9)).foregroundStyle(.yellow)
                    }
                }
            }
            .padding(.vertical, 6)
            .background(Theme.card, in: .rect(cornerRadius: Theme.cardRadius))
            .clipShape(.rect(cornerRadius: Theme.cardRadius))
            VStack(alignment: .leading, spacing: 6) {
                legend(.green, "The first eight go straight to the round of 16")
                legend(.orange, "From the 9th to the 24th: the knockout play-offs, over two legs")
                Text("Each club plays eight matches, against eight others. The last twelve are out, in grey.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4)
        } else {
            LoadingView(failed: ucl.failedTables.contains(season)) { await ucl.fetchTable(season, force: true) }
        }
    }

    private func legend(_ color: Color, _ text: String) -> some View {
        HStack(spacing: 6) {
            Capsule().fill(color).frame(width: 14, height: 3)
            Text(text).font(.caption).foregroundStyle(.secondary)
        }
    }

    // MARK: Knockout

    /// The rounds from the last one played to the first: the final on top once it is known.
    @ViewBuilder private func knockout(_ season: Int) -> some View {
        if let matches = ucl.seasons[season] {
            let rounds = Knockout.rounds(matches)
            if rounds.isEmpty {
                ContentUnavailableView("Not drawn yet", systemImage: "trophy",
                                       description: Text("The knockout rounds are drawn once the league phase is over, at the end of January."))
                    .padding(.top, 20)
            } else {
                // The tree from the round of 16 on; the rounds it does not hold as cards, each leg told.
                let ranks = Dictionary((ucl.tables[season] ?? []).map { ($0.team.id, $0.rank) }, uniquingKeysWith: { a, _ in a })
                let tree = Knockout.tree(rounds, ranks: ranks)
                if let tree {
                    bracket(tree).padding(.horizontal, -Theme.margin)
                }
                ForEach(rounds.reversed().filter { tree == nil || !Knockout.treeRounds.contains($0.round) }) { round in
                    VStack(spacing: 10) {
                        SectionTitle(round.round.title)
                        ForEach(round.ties) { TieCard(tie: $0) }
                    }
                }
            }
            PlayoffRules(lines: [
                "The clubs ranked 9th to 24th of the league phase meet in play-offs; the eight winners join the first eight in the round of 16.",
                "Every tie is played over two legs, home and away, and goes to the club with more goals over both. Level, it goes to extra time, then to penalties.",
                "The final is one match on neutral ground.",
            ])
            .padding(.horizontal, -Theme.margin)
        } else {
            LoadingView(failed: ucl.failedSeasons.contains(season)) { await ucl.fetchSeason(season, force: true) }
        }
    }

    // MARK: The tree

    private func bracket(_ tree: [[Tie?]]) -> some View {
        let titles = ["Round of 16", "Quarters", "Semis", "Final"]
        let rounds = tree.enumerated().map { level, ties in
            BracketRound(title: titles[level], nodes: ties.enumerated().map { place, tie in
                tie.map(node) ?? waiting(level: level, place: place, below: level > 0 ? tree[level - 1] : [])
            })
        }
        let final = tree.last?.first.flatMap { $0 }
        let hidden = final.map { tie in tie.legs.contains { model.spoils($0.game) } } ?? true
        let winner = hidden ? nil : final.flatMap { tie in [tie.first, tie.second].first { $0.id == tie.winner } }
        return BracketView(rounds: rounds, champion: winner.map { BracketChampion(name: $0.shortName ?? $0.name, logo: $0.logo) }, halves: [])
    }

    /// A tie of the tree: the goals of each club over the legs, and under them the legs one by one, or
    /// when the next one is played. It opens the leg being played, else the last one played, else the first.
    private func node(_ tie: Tie) -> BracketNode {
        // In no-spoiler mode a tie with a result still hidden says who plays and no more.
        let hidden = tie.legs.contains { model.spoils($0.game) }
        let decided = !hidden && tie.winner != nil
        func line(_ team: TeamRef, goals: Int?, penalties: Int?) -> BracketLine {
            let figure = [goals.map(String.init) ?? "", penalties.map { "(\($0))" } ?? ""].filter { !$0.isEmpty }.joined(separator: " ")
            return BracketLine(name: team.shortName ?? team.name, logo: team.logo, figure: hidden ? "" : figure,
                               bold: decided && tie.winner == team.id, dimmed: decided && tie.winner != team.id)
        }
        var node = BracketNode(id: tie.id, top: line(tie.first, goals: tie.firstGoals, penalties: tie.firstPenalties),
                               bottom: line(tie.second, goals: tie.secondGoals, penalties: tie.secondPenalties))
        let started = tie.legs.filter { $0.state != "pre" }
        let next = tie.legs.first { $0.state == "pre" }
        func side(_ match: Match, _ team: TeamRef) -> Int { (match.home.team.id == team.id ? match.home : match.away).score ?? 0 }
        var parts: [String] = []
        if !hidden, tie.legs.count > 1 {
            // Each leg as the card reads: the club on top first.
            parts.append(started.map { "\(side($0, tie.first))–\(side($0, tie.second))" }.joined(separator: ", "))
        }
        if let next, let date = next.date {
            parts.append((tie.legs.count > 1 ? (next.leg == 2 ? "2nd leg " : "1st leg ") : "") + NFLDates.short.string(from: date))
        } else if !hidden, tie.firstPenalties != nil {
            parts.append("on penalties")
        } else if hidden || tie.legs.count == 1, let date = tie.legs.last?.date {
            parts.append(NFLDates.short.string(from: date))
        }
        node.footer = parts.filter { !$0.isEmpty }.joined(separator: " · ")
        node.live = tie.live
        node.route = (tie.legs.first(where: \.live) ?? started.last ?? tie.legs.first).map { .ucl(.match($0.id)) }
        return node
    }

    /// A place of the tree nobody is drawn for yet: the clubs already through from the round before stand in it.
    private func waiting(level: Int, place: Int, below: [Tie?]) -> BracketNode {
        func through(_ index: Int) -> BracketLine {
            guard below.indices.contains(index), let tie = below[index], !tie.legs.contains(where: { model.spoils($0.game) }),
                  let team = [tie.first, tie.second].first(where: { $0.id == tie.winner }) else { return BracketLine() }
            return BracketLine(name: team.shortName ?? team.name, logo: team.logo)
        }
        return BracketNode(id: "waiting-\(level)-\(place)", top: through(2 * place), bottom: through(2 * place + 1))
    }

    // MARK: Scorers

    private func scorers(_ season: Int) -> some View {
        let stat = ucl.scorerStat
        return VStack(spacing: 14) {
            HStack(spacing: 6) {
                ForEach(ScorerStat.allCases, id: \.self) { option in
                    Button {
                        withAnimation(.snappy) { ucl.scorerStat = option }
                    } label: {
                        Text(option.title)
                            .font(.footnote.weight(option == stat ? .semibold : .regular))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(option == stat ? AnyShapeStyle(.tint.opacity(0.16)) : AnyShapeStyle(Theme.card), in: .capsule)
                            .foregroundStyle(option == stat ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                    }
                    .buttonStyle(.flat)
                }
                Spacer()
            }
            if let leaders = ucl.scorers[SoccerModel.key(stat, season)] {
                Rows(leaders) { ScorerRow(leader: $0, unit: stat.unit) }
                    .modifier(InsetCard())
            } else {
                LoadingView(failed: ucl.failedScorers.contains(SoccerModel.key(stat, season))) { await ucl.fetchScorers(stat, season, force: true) }
            }
        }
        .padding(.horizontal, Theme.margin)
        .sensoryFeedback(.selection, trigger: stat)
    }
}

/// A player of a ranking: his rank, his portrait (his club's crest until one is found), his name and his
/// figure.
private struct ScorerRow: View {
    let leader: Leader
    let unit: String
    @Environment(\.pane) private var pane
    @Environment(SoccerModel.self) private var ucl

    var body: some View {
        let route = Route.ucl(.player(leader.athlete))
        PaneLink(value: route) {
            HStack(spacing: 10) {
                Text("\(leader.rank)")
                    .font(.footnote.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(leader.rank <= 3 ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                    .frame(width: 20, alignment: .trailing)
                SoccerPortrait(id: leader.athlete, name: leader.name, club: ucl.teams[leader.teamID]?.name ?? "", espn: leader.headshot, size: 36) {
                    Logo(url: leader.logo, size: 30)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(leader.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                    Text([leader.team, leader.games.isEmpty ? "" : "\(leader.games) matches"].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.caption).monospacedDigit().foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 0) {
                    Text(leader.value).font(.title3.weight(.bold)).monospacedDigit()
                    Text(unit).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 7)
            .contentShape(.rect)
            .listRowMark(pane?.selected == route)
        }
        .buttonStyle(.flat)
    }
}

/// Two clubs over a round: the goals of each leg, and of both together. Under them, a way to each leg.
private struct TieCard: View {
    let tie: Tie
    @Environment(AppModel.self) private var model

    private static let column: CGFloat = 30

    var body: some View {
        // In no-spoiler mode a tie with a result still hidden says who plays and no more.
        let hidden = tie.legs.contains { model.spoils($0.game) }
        VStack(spacing: 8) {
            row(tie.first, goals: tie.firstGoals, penalties: tie.firstPenalties, hidden: hidden)
            row(tie.second, goals: tie.secondGoals, penalties: tie.secondPenalties, hidden: hidden)
            Divider()
            HStack(spacing: 8) {
                ForEach(tie.legs) { leg in
                    PaneLink(value: Route.ucl(.match(leg.id))) {
                        HStack(spacing: 4) {
                            Text(label(leg)).lineLimit(1)
                            Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold))
                        }
                        .font(.caption.weight(.medium))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(.tint.opacity(0.12), in: .capsule)
                        .foregroundStyle(.tint)
                    }
                    .buttonStyle(.flat)
                }
                Spacer(minLength: 0)
            }
        }
        .card(padding: 12)
    }

    /// "1st leg · 28 Apr", or the day alone for a final.
    private func label(_ leg: Match) -> String {
        let day = leg.date.map { NFLDates.short.string(from: $0) } ?? ""
        let name = leg.leg.map { $0 == 1 ? "1st leg" : "2nd leg" } ?? "Match"
        return [name, day].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private func row(_ team: TeamRef, goals: Int?, penalties: Int?, hidden: Bool) -> some View {
        let lost = !hidden && tie.winner != nil && tie.winner != team.id
        let won = !hidden && tie.winner == team.id
        return PaneLink(value: Route.ucl(.team(team.id))) {
            HStack(spacing: 8) {
                Logo(url: team.logo, size: 26).opacity(lost ? 0.75 : 1)
                Text(team.shortName ?? team.name).font(.body.weight(won ? .semibold : .regular)).lineLimit(1)
                Spacer(minLength: 4)
                if !hidden {
                    // Each leg, when there are two, then both together.
                    if tie.legs.count > 1 {
                        ForEach(tie.legs) { leg in
                            let side = leg.home.team.id == team.id ? leg.home : leg.away
                            Text(leg.state == "pre" ? "" : side.score.map(String.init) ?? "")
                                .font(.subheadline).monospacedDigit().foregroundStyle(.secondary)
                                .frame(width: TieCard.column)
                        }
                    }
                    HStack(spacing: 3) {
                        if let penalties {
                            Text("(\(penalties))").font(.footnote).monospacedDigit().foregroundStyle(.secondary)
                        }
                        Text(goals.map(String.init) ?? "").font(.title3.weight(lost ? .regular : .bold)).monospacedDigit()
                    }
                    .frame(minWidth: TieCard.column, alignment: .trailing)
                }
            }
            .foregroundStyle(lost ? .secondary : .primary)
            .contentShape(.rect)
        }
        .buttonStyle(.flat)
    }
}
