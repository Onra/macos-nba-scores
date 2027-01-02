import LeagueKit
import NBAKit
import SoccerKit
import SwiftUI

/// The tables of a season of the Champions League: the league phase as one table of 36 clubs, the
/// knockout rounds as a bracket, and the players ranked on their goals or their assists.
struct TVSoccerTablesPage: View {
    @Environment(AppModel.self) private var model
    @Environment(SoccerModel.self) private var ucl

    static let columns = ["PTS", "P", "W", "D", "L", "GF", "GA", "GD"]

    var body: some View {
        @Bindable var ucl = ucl
        let table = ucl.table
        let season = ucl.shownSeason
        TVPage {
            HStack(spacing: 30) {
                Picker("Table", selection: $ucl.table) {
                    ForEach(SoccerTable.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .frame(width: 900)
                Spacer()
                seasonMenu
            }
            .tvMargins()
            .padding(.top, 40)
            .focusSection()
            if season == 0 {
                TVLoading(failed: ucl.failedDays.contains("")) { await ucl.fetchCurrent() }
            } else {
                switch table {
                case .league: league(season)
                case .knockout: knockout(season)
                case .scorers: scorers(season)
                }
            }
        }
        .task(id: [table.rawValue, "\(season)", ucl.scorerStat.rawValue]) { await load(table, season) }
    }

    private func load(_ table: SoccerTable, _ season: Int) async {
        if season == 0 {
            await ucl.fetchCurrent()
            return
        }
        switch table {
        case .league:
            await ucl.fetchTable(season)
        case .knockout:
            await ucl.fetchSeason(season)
            // The places of the league phase lay the round of 16 out while the draw is not known.
            if ucl.tables[season] == nil { await ucl.fetchTable(season) }
        case .scorers:
            await ucl.fetchScorers(ucl.scorerStat, season)
        }
    }

    /// Every season since the league phase replaced the groups.
    @ViewBuilder private var seasonMenu: some View {
        let season = ucl.shownSeason
        if ucl.season >= SoccerModel.firstSeason {
            Menu {
                Picker("Season", selection: Binding(get: { season }, set: { ucl.tableSeason = $0 == ucl.season ? nil : $0 })) {
                    ForEach(Array(stride(from: ucl.season, through: SoccerModel.firstSeason, by: -1)), id: \.self) { year in
                        Text(SoccerModel.label(year)).tag(year)
                    }
                }
            } label: {
                Label(SoccerModel.label(season), systemImage: "calendar")
            }
        }
    }

    // MARK: League phase

    /// The table cut where the league phase cuts it: the eight that go straight to the round of 16, the
    /// sixteen of the play-offs, and the twelve that are out.
    @ViewBuilder private func league(_ season: Int) -> some View {
        if let lines = ucl.tables[season] {
            zone("\(TVSoccer.ordinal(1)) to \(TVSoccer.ordinal(SoccerKit.Table.direct)) · Straight to the round of 16", lines.filter { $0.zone == .direct })
            zone("\(TVSoccer.ordinal(SoccerKit.Table.direct + 1)) to \(TVSoccer.ordinal(SoccerKit.Table.through)) · Knockout play-offs, over two legs",
                 lines.filter { $0.zone == .playoff })
            zone("From \(TVSoccer.ordinal(SoccerKit.Table.through + 1)) · Out", lines.filter { $0.zone == .out })
            TVBlock {
                Text("Each club plays eight matches, against eight others. The first eight go straight to the round of 16; the clubs ranked 9th to 24th meet in play-offs over two legs; the last twelve are out.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            .tvMargins()
        } else {
            TVLoading(failed: ucl.failedTables.contains(season)) { await ucl.fetchTable(season, force: true) }
        }
    }

    @ViewBuilder private func zone(_ title: String, _ lines: [TableLine]) -> some View {
        if !lines.isEmpty {
            TVTable(title: title, lead: "Club", columns: TVSoccerTablesPage.columns,
                    lines: lines.map { line in
                        TVLine(id: line.id, rank: "\(line.rank)", mark: .logo(line.team.logo),
                               title: TVSoccer.name(line.team) + (model.isFavorite(team: line.team.id) ? " ★" : ""),
                               values: ["\(line.points)", "\(line.played)", "\(line.wins)", "\(line.draws)", "\(line.losses)",
                                        "\(line.goalsFor)", "\(line.goalsAgainst)", line.difference],
                               strong: [0], dim: line.zone == .out, route: line.team.id.isEmpty ? nil : .ucl(.team(line.team.id)))
                    },
                    columnWidth: 100)
                .tvMargins()
        }
    }

    // MARK: Knockout

    /// The bracket from the round of 16 on; the rounds it does not hold as shelves of ties.
    @ViewBuilder private func knockout(_ season: Int) -> some View {
        if let matches = ucl.seasons[season] {
            let rounds = Knockout.rounds(matches)
            if rounds.isEmpty {
                ContentUnavailableView("Not drawn yet", systemImage: "trophy",
                                       description: Text("The knockout rounds are drawn once the league phase is over, at the end of January."))
                    .frame(maxWidth: .infinity, minHeight: 400)
            } else {
                let ranks = Dictionary((ucl.tables[season] ?? []).map { ($0.team.id, $0.rank) }, uniquingKeysWith: { a, _ in a })
                let tree = Knockout.tree(rounds, ranks: ranks)
                if let tree { bracket(tree) }
                ForEach(rounds.reversed().filter { tree == nil || !Knockout.treeRounds.contains($0.round) }) { round in
                    TVShelf(round.round.title) {
                        ForEach(round.ties) { TVSoccerTieCard(node: node($0)) }
                    }
                }
            }
            TVBlock {
                VStack(alignment: .leading, spacing: 10) {
                    Text("HOW IT WORKS").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    Text("The clubs ranked 9th to 24th of the league phase meet in play-offs; the eight winners join the first eight in the round of 16.")
                    Text("Every tie is played over two legs, home and away, and goes to the club with more goals over both. Level, it goes to extra time, then to penalties.")
                    Text("The final is one match on neutral ground.")
                }
                .font(.callout)
            }
            .tvMargins()
        } else {
            TVLoading(failed: ucl.failedSeasons.contains(season)) { await ucl.fetchSeason(season, force: true) }
        }
    }

    private func bracket(_ tree: [[Tie?]]) -> some View {
        let titles = ["Round of 16", "Quarter-finals", "Semi-finals", "Final"]
        let rounds = tree.enumerated().map { level, ties in
            TVBracketRound(title: level < titles.count ? titles[level] : "", nodes: ties.enumerated().map { place, tie in
                tie.map(node) ?? waiting(level: level, place: place, below: level > 0 ? tree[level - 1] : [])
            })
        }
        let final = tree.last?.first.flatMap { $0 }
        let hidden = final.map { tie in tie.legs.contains { model.spoils($0.game) } } ?? true
        let winner = hidden ? nil : final.flatMap { tie in [tie.first, tie.second].first { $0.id == tie.winner } }
        return TVBracket(rounds: rounds, champion: winner.map { (TVSoccer.name($0), $0.logo) })
    }

    /// A tie as a card: the goals of each club over the legs, and under them the legs one by one, or
    /// when the next one is played. It opens the leg being played, else the last one played, else the first.
    private func node(_ tie: Tie) -> TVBracketNode {
        // In no-spoiler mode a tie with a result still hidden says who plays and no more.
        let hidden = tie.legs.contains { model.spoils($0.game) }
        let decided = !hidden && tie.winner != nil
        func line(_ team: TeamRef, goals: Int?, penalties: Int?) -> TVBracketLine {
            let figure = [goals.map(String.init) ?? "", penalties.map { "(\($0))" } ?? ""].filter { !$0.isEmpty }.joined(separator: " ")
            return TVBracketLine(name: TVSoccer.name(team), logo: team.logo, figure: hidden ? "" : figure,
                                 bold: decided && tie.winner == team.id, dimmed: decided && tie.winner != team.id)
        }
        var node = TVBracketNode(id: tie.id, top: line(tie.first, goals: tie.firstGoals, penalties: tie.firstPenalties),
                                 bottom: line(tie.second, goals: tie.secondGoals, penalties: tie.secondPenalties))
        let started = tie.legs.filter { $0.state != "pre" }
        let next = tie.legs.first { $0.state == "pre" }
        func goals(_ match: Match, _ team: TeamRef) -> Int { (match.home.team.id == team.id ? match.home : match.away).score ?? 0 }
        var parts: [String] = []
        if !hidden, tie.legs.count > 1 {
            // Each leg as the card reads: the club on top first.
            parts.append(started.map { "\(goals($0, tie.first))–\(goals($0, tie.second))" }.joined(separator: ", "))
        }
        if let next, let date = next.date {
            parts.append((tie.legs.count > 1 ? (next.leg == 2 ? "2nd leg " : "1st leg ") : "") + TVSoccer.day(date))
        } else if !hidden, tie.firstPenalties != nil {
            parts.append("on penalties")
        } else if hidden || tie.legs.count == 1, let date = tie.legs.last?.date {
            parts.append(TVSoccer.day(date))
        }
        node.footer = parts.filter { !$0.isEmpty }.joined(separator: " · ")
        node.live = tie.live
        node.route = (tie.legs.first(where: \.live) ?? started.last ?? tie.legs.first).map { .ucl(.match($0.id)) }
        return node
    }

    /// A place of the bracket nobody is drawn for yet: the clubs already through from the round before stand in it.
    private func waiting(level: Int, place: Int, below: [Tie?]) -> TVBracketNode {
        func through(_ index: Int) -> TVBracketLine {
            guard below.indices.contains(index), let tie = below[index], !tie.legs.contains(where: { model.spoils($0.game) }),
                  let team = [tie.first, tie.second].first(where: { $0.id == tie.winner }) else { return TVBracketLine() }
            return TVBracketLine(name: TVSoccer.name(team), logo: team.logo)
        }
        return TVBracketNode(id: "waiting-\(level)-\(place)", top: through(2 * place), bottom: through(2 * place + 1))
    }

    // MARK: Scorers

    /// The players ranked on the figure picked above them. A line opens the player.
    private func scorers(_ season: Int) -> some View {
        @Bindable var ucl = ucl
        let stat = ucl.scorerStat
        let key = SoccerModel.key(stat, season)
        let leaders = ucl.scorers[key]
        return VStack(alignment: .leading, spacing: 20) {
            TVHeading(title: "Top \(stat.title.lowercased())", subtitle: "Champions League \(SoccerModel.label(season))") {
                Picker("Ranked on", selection: $ucl.scorerStat) {
                    ForEach(ScorerStat.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .frame(width: 500)
            }
            .focusSection()
            if let leaders {
                if leaders.isEmpty {
                    TVSoccerNote(text: "Nobody yet", symbol: "soccerball")
                } else {
                    TVTable(lead: "Player", columns: ["Matches", stat.unit],
                            lines: leaders.map { leader in
                                let portrait = leader.headshot ?? ucl.portraits[leader.athlete]
                                return TVLine(id: leader.id, rank: "\(leader.rank)", mark: portrait.map { .headshot($0) } ?? .logo(leader.logo),
                                              title: leader.name, subtitle: ucl.teams[leader.teamID].map(TVSoccer.name) ?? leader.team,
                                              values: [leader.games, leader.value], strong: [1],
                                              route: leader.athlete.isEmpty ? nil : .ucl(.player(leader.athlete)))
                            },
                            columnWidth: 180)
                        .tvMargins()
                }
            } else {
                TVLoading(failed: ucl.failedScorers.contains(key)) { await ucl.fetchScorers(stat, season, force: true) }
            }
        }
        // ESPN has a portrait of few footballers: FotMob's is looked for, one player after the other.
        .task(id: "\(key)-\(leaders?.count ?? -1)") {
            for leader in leaders ?? [] where leader.headshot == nil {
                await ucl.fetchPortrait(leader.athlete, name: leader.name, club: ucl.teams[leader.teamID]?.name ?? "")
            }
        }
    }
}

/// A tie of a round that the bracket does not hold, as a card of a shelf: it opens its match.
struct TVSoccerTieCard: View {
    let node: TVBracketNode

    var body: some View {
        if let route = node.route {
            NavigationLink(value: route) { label }.buttonStyle(.card)
        } else {
            label.modifier(TVPane()).focusable()
        }
    }

    private var label: some View {
        VStack(alignment: .leading, spacing: 12) {
            line(node.top)
            line(node.bottom)
            HStack(spacing: 8) {
                if node.live { Circle().fill(.red).frame(width: 10, height: 10) }
                Text(node.footer.isEmpty ? " " : node.footer).font(.caption).lineLimit(1)
                    .foregroundStyle(node.live ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
            }
        }
        .padding(24)
        .frame(width: 440, alignment: .leading)
    }

    private func line(_ line: TVBracketLine) -> some View {
        HStack(spacing: 14) {
            Logo(url: line.logo, size: 46)
            Text(line.name.isEmpty ? "TBD" : line.name).font(.callout.weight(line.bold ? .bold : .regular)).lineLimit(1)
            Spacer(minLength: 6)
            Text(line.figure).font(.callout.weight(line.bold ? .bold : .regular)).monospacedDigit()
        }
        .opacity(line.dimmed ? 0.5 : 1)
    }
}
