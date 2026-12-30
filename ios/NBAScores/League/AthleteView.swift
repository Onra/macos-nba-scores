import LeagueKit
import NBAKit
import SwiftUI

/// A player: who he is, his season with his ranks in the league, his games one by one, and his career.
struct AthleteView: View {
    let id: String
    @Environment(LeagueStore.self) private var store

    var body: some View {
        let player = store.players[id]
        ScrollView {
            VStack(spacing: 14) {
                if let player {
                    header(player)
                    if !player.status.isEmpty, player.status != "Active" { status(player) }
                    if !player.highlights.isEmpty { highlights(player) }
                    facts(player)
                    if !player.log.isEmpty { log(player) }
                    if !player.awards.isEmpty { awards(player) }
                    salary(player)
                    ForEach(player.career) { career($0) }
                } else {
                    LoadingView(failed: store.failedPlayers.contains(id)) { await store.fetchPlayer(id, force: true) }
                }
            }
            .padding(.horizontal, Theme.margin)
            .padding(.bottom, 24)
        }
        .background(Theme.page)
        .navigationTitle(player?.name ?? "Player")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if let player { CompareButton(sport: store.sport, id: id, name: player.name) }
            }
            ToolbarItem(placement: .topBarTrailing) {
                if let player {
                    FavoriteButton(item: SearchResult(kind: .player, target: id, name: player.name, subtitle: player.team, image: player.headshot))
                }
            }
        }
        .refreshable { await store.fetchPlayer(id, force: true) }
        .task(id: id) { await store.fetchPlayer(id) }
    }

    private func header(_ player: AthleteCard) -> some View {
        Band(colors: store.colors(team: player.teamID)) {
            HStack(alignment: .bottom, spacing: 0) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(player.name)
                        .font(.title2.weight(.bold))
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                    Text([player.jersey.isEmpty ? "" : "#\(player.jersey)", player.position].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.subheadline.weight(.medium))
                        .opacity(0.85)
                    if !player.teamID.isEmpty, !player.team.isEmpty {
                        PaneLink(value: store.route(team: player.teamID)) {
                            HStack(spacing: 6) {
                                Logo(url: store.teams[player.teamID]?.logo, size: 20, dark: true)
                                Text(player.team).font(.subheadline.weight(.semibold))
                                Image(systemName: "chevron.right").font(.caption2.weight(.bold)).opacity(0.7)
                            }
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.leading, 18)
                .padding(.vertical, 18)
                Spacer(minLength: 4)
                RemoteImage(player.headshot)
                    .frame(width: 150, height: 110)
                    .padding(.top, 12)
            }
        }
    }

    private func status(_ player: AthleteCard) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "cross.case.fill").foregroundStyle(StatusPill.color(player.status))
            Text(player.status).font(.subheadline.weight(.semibold))
            Spacer()
        }
        .card()
    }

    /// The figures of his season that count for his position, each with his rank in the league.
    private func highlights(_ player: AthleteCard) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Caption(player.highlightsTitle.replacingOccurrences(of: " stats", with: ""))
            HStack(alignment: .top, spacing: 0) {
                ForEach(player.highlights.prefix(4)) { figure in
                    VStack(spacing: 3) {
                        Text(figure.value).font(.title2.weight(.bold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                        Text(figure.label).font(.caption2).foregroundStyle(.secondary).multilineTextAlignment(.center).lineLimit(2)
                        if !figure.rank.isEmpty, figure.rank != "-" {
                            Text(figure.rank).font(.caption2.weight(.bold)).foregroundStyle(.tint)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .card()
    }

    private func facts(_ player: AthleteCard) -> some View {
        let rows: [(String, String)] = [
            ("Age", player.age.map(String.init) ?? ""),
            ("Height · Weight", [player.height, player.weight].filter { !$0.isEmpty }.joined(separator: " · ")),
            ("Experience", player.experience),
            ("College", player.college),
            ("Draft", player.draft),
            ("Born in", player.birthplace),
        ].filter { !$0.1.isEmpty }
        return VStack(spacing: 0) {
            ForEach(rows, id: \.0) { row in
                FactRow(label: row.0, value: row.1)
                if row.0 != rows.last?.0 { Divider() }
            }
        }
        .modifier(InsetCard())
    }

    /// His games of the season, the latest first: the opponent stays on the left, the figures scroll.
    private func log(_ player: AthleteCard) -> some View {
        // Football counts its games by the week; the others date them. A long season shows its latest games.
        let weekly = player.log.contains { $0.week > 0 }
        let rows: [StatRow<AthleteGame>] = [.header(weekly ? "Week" : "Date")] + player.log.prefix(25).map { game in
            StatRow(id: game.id, item: game, cells: game.values.map { StatCell($0) }, route: store.route(game: game.id))
        }
        return VStack(spacing: 10) {
            SectionTitle("Game log")
            StatTable(columns: player.logLabels, widths: widths(player.logLabels, player.log.map(\.values)), leadWidth: weekly ? 150 : 172, rows: rows) { game in
                HStack(spacing: 6) {
                    Text(weekly ? "\(game.week)" : game.date.map(NFLDates.short.string) ?? "")
                        .font(.footnote).monospacedDigit().foregroundStyle(.secondary)
                        .frame(width: weekly ? 20 : 46, alignment: .leading)
                    Text(game.atHome ? "vs" : "@").font(.caption).foregroundStyle(.tertiary)
                    Logo(url: game.oppLogo, size: 20)
                    Text(game.opp).font(.subheadline.weight(.medium))
                    Text(game.result)
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(game.result == "W" ? .green : game.result == "L" ? .red : .secondary)
                }
            }
            .padding(.vertical, 8)
            .background(Theme.card, in: .rect(cornerRadius: Theme.cardRadius))
        }
    }

    private func awards(_ player: AthleteCard) -> some View {
        VStack(spacing: 10) {
            SectionTitle("Awards")
            VStack(spacing: 0) {
                ForEach(player.awards) { award in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Image(systemName: "medal").foregroundStyle(.secondary)
                        Text(award.name).font(.subheadline.weight(.medium))
                        Spacer(minLength: 8)
                        Text(award.seasons.joined(separator: ", ")).font(.footnote).monospacedDigit().foregroundStyle(.secondary)
                            .multilineTextAlignment(.trailing)
                    }
                    .padding(.vertical, 10)
                    if award.id != player.awards.last?.id { Divider() }
                }
            }
            .modifier(InsetCard())
        }
    }

    /// What his contracts add up to, then season by season, where ESPN has them: the NFL.
    @ViewBuilder private func salary(_ player: AthleteCard) -> some View {
        let rows = player.salaryRows()
        if !rows.isEmpty {
            VStack(spacing: 10) {
                SectionTitle("Salary")
                if let earnings = player.earnings() {
                    EarningsCard(earnings: earnings, note: "A season to come is not all guaranteed: a team can release the player.")
                }
                Rows(rows) { salary in
                    HStack(spacing: 8) {
                        Text(salary.season).monospacedDigit()
                        Text(salary.team).font(.caption).foregroundStyle(.secondary)
                        Spacer(minLength: 4)
                        Text(salary.amount).monospacedDigit()
                    }
                    .font(.subheadline.weight(salary.current ? .bold : .regular))
                    .padding(.vertical, 9)
                }
                .modifier(InsetCard())
            }
        }
    }

    /// One table of his career, season by season, the latest first, with its total.
    private func career(_ table: CareerTable) -> some View {
        var rows: [StatRow<CareerLine>] = [.header("Season")]
        rows += table.seasons.reversed().map { line in
            StatRow(id: line.id, item: line, cells: line.values.map { StatCell($0) },
                    route: line.teamID.isEmpty ? nil : store.route(team: line.teamID))
        }
        if table.seasons.count > 1, !table.totals.isEmpty {
            rows.append(StatRow(id: "total", item: CareerLine(season: 0, team: "Career"), cells: table.totals.map { StatCell($0) }, total: true))
        }
        return VStack(spacing: 10) {
            SectionTitle("\(table.title) by season")
            StatTable(columns: table.labels, widths: widths(table.labels, table.seasons.map(\.values) + [table.totals]), leadWidth: 104, rows: rows) { line in
                HStack(spacing: 6) {
                    if line.season > 0 {
                        Text(String(line.season)).font(.subheadline.weight(.medium)).monospacedDigit()
                        Text(line.team).font(.caption2).foregroundStyle(.tertiary)
                    } else {
                        Text(line.team).font(.subheadline.weight(.semibold))
                    }
                }
            }
            .padding(.vertical, 8)
            .background(Theme.card, in: .rect(cornerRadius: Theme.cardRadius))
        }
    }

    /// Each column as wide as its longest figure.
    private func widths(_ labels: [String], _ lines: [[String]]) -> [CGFloat] {
        labels.indices.map { i in
            let longest = ([labels[i]] + lines.map { i < $0.count ? $0[i] : "" }).map(\.count).max() ?? 0
            return max(40, CGFloat(longest) * 8.5 + 14)
        }
    }
}
