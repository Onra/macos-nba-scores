import NBAKit
import NFLKit
import SwiftUI

/// The tables of an NFL season: the eight divisions, the two conferences as the playoffs would seed
/// them, the playoffs themselves, and the players ranked on a figure.
struct NFLStandingsView: View {
    @Environment(NFLModel.self) private var nfl

    static let divisionColumns = ["W", "L", "T", "PCT", "PF", "PA", "DIFF", "HOME", "AWAY", "DIV", "CONF", "STRK"]
    static let divisionWidths: [CGFloat] = [30, 30, 28, 48, 44, 44, 50, 50, 50, 46, 50, 48]
    static let conferenceColumns = ["W-L", "PCT", "DIFF", "DIV", "CONF", "STRK"]
    static let conferenceWidths: [CGFloat] = [58, 48, 50, 46, 50, 48]

    /// The playoffs once they have started, the divisions the rest of the year.
    private var table: NFLTable { nfl.standingsTable ?? (nfl.week(nfl.currentWeek)?.type == 3 ? .playoffs : .division) }
    private var season: Int { min(max(nfl.standingsSeason ?? nfl.season, NFLStandings.firstSeason), max(nfl.season, NFLStandings.firstSeason)) }

    var body: some View {
        let table = table, season = season
        ScrollView {
            VStack(spacing: 18) {
                Picker("Table", selection: Binding(get: { table }, set: { nfl.standingsTable = $0 })) {
                    ForEach(NFLTable.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, Theme.margin)
                if nfl.season == 0 {
                    LoadingView(failed: !nfl.failedWeeks.isEmpty) { await nfl.fetchCurrent() }
                } else {
                    switch table {
                    case .division, .conference:
                        Group {
                            if let standings = nfl.standings[season] {
                                if table == .division { divisions(standings) } else { conferences(standings) }
                                legend(standings)
                            } else {
                                LoadingView(failed: nfl.failedStandings.contains(season)) { await nfl.fetchStandings(season, force: true) }
                            }
                        }
                        .padding(.horizontal, Theme.margin)
                    case .playoffs:
                        NFLPlayoffsView(season: season).padding(.horizontal, Theme.margin)
                    case .players:
                        NFLLeadersView(season: season)
                    }
                }
            }
            .padding(.bottom, 24)
        }
        .background(Theme.page)
        .navigationTitle("Standings")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { seasonMenu }
            ToolbarSpacer(.fixed, placement: .topBarTrailing)
            ToolbarItem(placement: .topBarTrailing) { SportMenu() }
        }
        .refreshable { await load(table, season, force: true) }
        .task(id: [table.rawValue, "\(season)"]) { await load(table, season) }
    }

    private func load(_ table: NFLTable, _ season: Int, force: Bool = false) async {
        guard season > 0 else { return }
        switch table {
        case .division, .conference: await nfl.fetchStandings(season, force: force)
        case .playoffs:
            await nfl.fetchStandings(season, force: force)
            await nfl.fetchPlayoffs(season, force: force)
        case .players: await nfl.fetchLeaders(nfl.leaderStat, season: season, force: force)
        }
    }

    /// Every season since the league took the shape it has: eight divisions of four, since 2002.
    private var seasonMenu: some View {
        let season = season
        return Menu {
            if nfl.season >= NFLStandings.firstSeason {
                Picker("Season", selection: Binding(get: { season }, set: { nfl.standingsSeason = $0 })) {
                    ForEach(Array(stride(from: nfl.season, through: NFLStandings.firstSeason, by: -1)), id: \.self) { year in
                        Text(String(year)).tag(year)
                    }
                }
            }
        } label: {
            Text(season > 0 ? String(season) : "Season").font(.subheadline.weight(.semibold)).monospacedDigit()
        }
    }

    // MARK: Divisions

    @ViewBuilder private func divisions(_ standings: NFLStandings) -> some View {
        ForEach(standings.conferences) { conference in
            ForEach(conference.divisions) { division in
                let rows: [StatRow<NFLStanding>] = [.header(division.name)] + division.teams.map { line in
                    StatRow(id: line.id, item: line,
                            cells: [StatCell("\(line.wins)", bold: true), StatCell("\(line.losses)", bold: true), StatCell("\(line.ties)"),
                                    StatCell(line.pct), StatCell("\(line.pointsFor)"), StatCell("\(line.pointsAgainst)"),
                                    StatCell(NFLStandingsView.signed(line.diff)), StatCell(line.home), StatCell(line.road),
                                    StatCell(line.division), StatCell(line.conference), StatCell(line.streak)],
                            route: .nfl(.team(line.team.id)))
                }
                table(NFLStandingsView.divisionColumns, NFLStandingsView.divisionWidths, rows, seeded: false)
            }
        }
    }

    // MARK: Conferences

    /// A conference by seed: the playoffs take the first seven, under whom a line is drawn.
    @ViewBuilder private func conferences(_ standings: NFLStandings) -> some View {
        ForEach(standings.conferences) { conference in
            let rows: [StatRow<NFLStanding>] = [.header(conference.name)] + conference.seeds.map { line in
                StatRow(id: line.id, item: line,
                        cells: [StatCell(line.record, bold: true), StatCell(line.pct), StatCell(NFLStandingsView.signed(line.diff)),
                                StatCell(line.division), StatCell(line.conference), StatCell(line.streak)],
                        route: .nfl(.team(line.team.id)),
                        cut: line.seed == NFLConference.playoffSpots ? .green : line.seed == 4 ? Color.secondary.opacity(0.5) : nil)
            }
            table(NFLStandingsView.conferenceColumns, NFLStandingsView.conferenceWidths, rows, seeded: true)
        }
    }

    private func table(_ columns: [String], _ widths: [CGFloat], _ rows: [StatRow<NFLStanding>], seeded: Bool) -> some View {
        StatTable(columns: columns, widths: widths, leadWidth: seeded ? 176 : 156, rowHeight: 42, rows: rows) { line in
            HStack(spacing: 8) {
                if seeded {
                    Text(line.seed > 0 ? "\(line.seed)" : "")
                        .font(.footnote)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .frame(width: 18, alignment: .trailing)
                }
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

    static func signed(_ value: Int) -> String { value > 0 ? "+\(value)" : "\(value)" }

    /// What the letters beside a team say, when one is there to explain.
    @ViewBuilder private func legend(_ standings: NFLStandings) -> some View {
        let marks = Set(standings.conferences.flatMap { $0.seeds.map(\.clincher) })
        let known: [(String, String)] = [("z", "First seed and a week of rest"), ("y", "Division won"), ("x", "In the playoffs"), ("*", "Home field"), ("e", "Out of the race, in grey")]
        let shown = known.filter { marks.contains($0.0) }
        if !shown.isEmpty || table == .conference {
            VStack(alignment: .leading, spacing: 6) {
                if table == .conference {
                    HStack(spacing: 6) {
                        Capsule().fill(.green).frame(width: 14, height: 3)
                        Text("Playoffs: four division winners, then three wild cards").font(.caption).foregroundStyle(.secondary)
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
}

/// The playoffs of a season: round by round once they are played, and before that the picture of the
/// race: who would be in today, who would meet whom, and who still chases a place.
struct NFLPlayoffsView: View {
    let season: Int
    @Environment(NFLModel.self) private var nfl

    var body: some View {
        // ESPN lists the games of the playoffs months ahead, between teams to be known: a round shows
        // once one of its teams is.
        let rounds = (nfl.playoffs[season] ?? []).filter { round in
            round.games.contains { $0.game.away.team.abbr != "TBD" || $0.game.home.team.abbr != "TBD" }
        }
        if !rounds.isEmpty {
            VStack(spacing: 10) {
                // The latest round first while the playoffs are played, as that is what is looked for.
                ForEach(rounds.reversed()) { round in
                    SectionTitle(round.label).padding(.top, 8)
                    ForEach(round.games) { NFLGameCard(game: $0) }
                }
            }
        } else if let standings = nfl.standings[season], nfl.playoffs[season] != nil || nfl.failedPlayoffs.contains(season) {
            picture(standings)
        } else {
            LoadingView(failed: nfl.failedPlayoffs.contains(season) && nfl.failedStandings.contains(season)) {
                await nfl.fetchStandings(season, force: true)
                await nfl.fetchPlayoffs(season, force: true)
            }
        }
    }

    @ViewBuilder private func picture(_ standings: NFLStandings) -> some View {
        VStack(spacing: 14) {
            Text("If the season ended today")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 4)
            ForEach(standings.conferences) { conference in
                let seeds = conference.seeds
                if seeds.count >= NFLConference.playoffSpots {
                    VStack(alignment: .leading, spacing: 0) {
                        Caption("\(conference.name) · Wild card round").padding(.bottom, 6)
                        seedRow(seeds[0], note: "Week of rest")
                        Divider()
                        ForEach([(1, 6), (2, 5), (3, 4)], id: \.0) { pair in
                            HStack(spacing: 6) {
                                seedRow(seeds[pair.1], note: nil)
                                Text("@").font(.footnote).foregroundStyle(.tertiary)
                                seedRow(seeds[pair.0], note: nil)
                            }
                            if pair.0 != 3 { Divider() }
                        }
                    }
                    .card()
                    let chasing = seeds.dropFirst(NFLConference.playoffSpots).filter { $0.clincher != "e" }
                    if !chasing.isEmpty {
                        VStack(alignment: .leading, spacing: 0) {
                            Caption("\(conference.name) · In the hunt").padding(.bottom, 6)
                            ForEach(Array(chasing)) { line in
                                seedRow(line, note: line.record)
                                if line.id != chasing.last?.id { Divider() }
                            }
                        }
                        .card()
                    }
                }
            }
        }
    }

    private func seedRow(_ line: NFLStanding, note: String?) -> some View {
        PaneLink(value: Route.nfl(.team(line.team.id))) {
            HStack(spacing: 8) {
                Text("\(line.seed)").font(.footnote).monospacedDigit().foregroundStyle(.secondary).frame(width: 18, alignment: .trailing)
                Logo(url: line.team.logo, size: 26)
                Text(note == nil ? line.team.abbr : line.team.shortName ?? line.team.name).font(.subheadline.weight(.medium)).lineLimit(1)
                if note == nil { Text(line.record).font(.caption).monospacedDigit().foregroundStyle(.secondary) }
                Spacer(minLength: 0)
                if let note { Text(note).font(.footnote).monospacedDigit().foregroundStyle(.secondary) }
            }
            .padding(.vertical, 9)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

/// The players of the league ranked on a figure: the figures side by side on top, the best 25 under them.
struct NFLLeadersView: View {
    /// The season, by the year it starts.
    let season: Int
    @Environment(NFLModel.self) private var nfl

    var body: some View {
        let stat = nfl.leaderStat
        let key = NFLLeaderKey(stat: stat, season: season)
        VStack(spacing: 14) {
            ScrollViewReader { proxy in
                ScrollView(.horizontal) {
                    HStack(spacing: 6) {
                        ForEach(NFLLeaderStat.allCases, id: \.self) { option in
                            Button {
                                withAnimation(.snappy) { nfl.leaderStat = option }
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
                if let leaders = nfl.leaders[key] {
                    Rows(leaders) { leader in
                        LeaderRow(leader: leader, unit: stat.unit, route: .nfl(.player(leader.athlete)))
                    }
                    .modifier(InsetCard())
                } else {
                    LoadingView(failed: nfl.failedLeaders.contains(key)) {
                        await nfl.fetchLeaders(stat, season: season, force: true)
                    }
                }
            }
            .padding(.horizontal, Theme.margin)
        }
        .sensoryFeedback(.selection, trigger: stat)
        .task(id: key) { await nfl.fetchLeaders(stat, season: season) }
    }
}
