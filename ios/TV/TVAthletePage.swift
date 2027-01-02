import LeagueKit
import NBAKit
import SwiftUI

/// A player of a league other than the NBA: who he is, the figures of his season, his games, his
/// career table by table, what he has won and, where it is known, what he earns.
struct TVAthletePage: View {
    let store: LeagueStore
    let id: String
    @Environment(AppModel.self) private var model

    var body: some View {
        Group {
            if let player = store.players[id] {
                TVPage {
                    header(player)
                    if !player.status.isEmpty, player.status != "Active" {
                        TVBlock {
                            Label(player.status, systemImage: "cross.case.fill").font(.headline)
                        }
                        .tvMargins()
                    }
                    if !player.highlights.isEmpty { highlights(player) }
                    facts(player)
                    if !player.log.isEmpty { log(player) }
                    if !player.awards.isEmpty { awards(player) }
                    ForEach(player.career) { career($0) }
                    salary(player)
                }
            } else {
                TVLoading(failed: store.failedPlayers.contains(id)) { await store.fetchPlayer(id, force: true) }
            }
        }
        .task(id: id) { await store.fetchPlayer(id) }
    }

    private func header(_ player: AthleteCard) -> some View {
        let item = SearchResult(kind: .player, target: id, name: player.name, subtitle: player.team, image: player.headshot)
        return TVHero(colors: [store.colors(team: player.teamID).band]) {
            HStack(alignment: .bottom, spacing: 50) {
                RemoteImage(player.headshot).frame(width: 380, height: 280)
                VStack(alignment: .leading, spacing: 14) {
                    Text(player.name).font(.title.weight(.bold)).lineLimit(2).minimumScaleFactor(0.7)
                    Text([player.jersey.isEmpty ? "" : "#\(player.jersey)", player.position].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.headline).foregroundStyle(.secondary)
                    HStack(spacing: 20) {
                        if !player.teamID.isEmpty, !player.team.isEmpty {
                            NavigationLink(value: store.route(team: player.teamID)) {
                                HStack(spacing: 12) {
                                    Logo(url: store.teams[player.teamID]?.logo, size: 40, dark: true)
                                    Text(player.team)
                                }
                            }
                        }
                        if model.sport == store.sport { TVFavoriteButton(item: item) }
                        TVCompareButton(sport: store.sport, id: id, name: player.name)
                    }
                    .padding(.top, 10)
                }
                Spacer(minLength: 0)
            }
        }
        .focusSection()
    }

    /// The figures of his season that count for his position, each with his rank in the league.
    private func highlights(_ player: AthleteCard) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            TVHeading(player.highlightsTitle.replacingOccurrences(of: " stats", with: ""))
            TVBlock {
                HStack(alignment: .top, spacing: 0) {
                    ForEach(player.highlights.prefix(6)) { figure in
                        VStack(spacing: 6) {
                            Text(figure.value).font(.title2.weight(.bold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
                            Text(figure.label.uppercased()).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                                .multilineTextAlignment(.center).lineLimit(2)
                            if !figure.rank.isEmpty, figure.rank != "-" {
                                Text(figure.rank).font(.caption.weight(.bold)).foregroundStyle(.tint)
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }
            .tvMargins()
        }
    }

    private func facts(_ player: AthleteCard) -> some View {
        let rows: [(label: String, value: String)] = [
            ("Age", player.age.map(String.init) ?? ""),
            ("Height · Weight", [player.height, player.weight].filter { !$0.isEmpty }.joined(separator: " · ")),
            ("Experience", player.experience),
            ("College", player.college),
            ("Draft", player.draft),
            ("Born in", player.birthplace),
        ].filter { !$0.1.isEmpty }
        return TVFacts(items: rows, columns: 3).tvMargins()
    }

    /// His games of the season, the latest first. Football counts its games by the week; the others date them.
    private func log(_ player: AthleteCard) -> some View {
        let weekly = player.log.contains { $0.week > 0 }
        return TVTable(title: "Game log", lead: weekly ? "Week" : "Game", columns: ["", "Score"] + player.logLabels,
                       lines: player.log.prefix(25).map { game in
                           TVLine(id: game.id, rank: weekly ? "\(game.week)" : "", mark: .logo(game.oppLogo),
                                  title: "\(game.atHome ? "vs" : "@") \(game.opp)",
                                  subtitle: weekly ? "" : game.date.map { $0.formatted(.dateTime.day().month(.abbreviated)) } ?? "",
                                  values: [game.result, game.score] + game.values, strong: [0], route: store.route(game: game.id))
                       },
                       columnWidth: TVTable.fit(player.logLabels.count + 2))
            .tvMargins()
    }

    private func awards(_ player: AthleteCard) -> some View {
        TVTable(title: "Awards", lead: "Award", columns: ["Seasons"],
                lines: player.awards.map { TVLine(id: $0.id, title: $0.name, values: [$0.seasons.joined(separator: ", ")]) },
                columnWidth: 700)
            .tvMargins()
    }

    /// One table of his career, season by season, the latest first, with its total.
    private func career(_ table: CareerTable) -> some View {
        TVTable(title: "\(table.title) by season", lead: "Season", columns: table.labels,
                lines: table.seasons.reversed().map { line in
                    TVLine(id: line.id, mark: .logo(store.teams[line.teamID]?.logo), title: String(line.season), subtitle: line.team,
                           values: line.values, route: line.teamID.isEmpty ? nil : store.route(team: line.teamID))
                },
                foot: table.seasons.count > 1 && !table.totals.isEmpty
                    ? TVLine(id: "total", title: "Career", values: table.totals, strong: Set(0..<table.totals.count)) : nil,
                columnWidth: TVTable.fit(table.labels.count))
            .tvMargins()
    }

    /// What his contracts add up to, then season by season, where ESPN has them: the NFL.
    @ViewBuilder private func salary(_ player: AthleteCard) -> some View {
        let rows = player.salaryRows()
        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: 16) {
                TVHeading("Salary")
                if let earnings = player.earnings() {
                    TVBlock {
                        EarningsCard(earnings: earnings, note: "A season to come is not all guaranteed: a team can release the player.")
                    }
                    .tvMargins()
                }
                TVTable(lead: "Season", columns: ["Salary"],
                        lines: rows.map { TVLine(id: $0.id, title: $0.season, subtitle: $0.team, values: [$0.amount], strong: $0.current ? [0] : []) },
                        columnWidth: 260)
                    .tvMargins()
            }
        }
    }
}
