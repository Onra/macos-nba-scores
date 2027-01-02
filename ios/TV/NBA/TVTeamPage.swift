import NBAKit
import SwiftUI

/// A team of the NBA in a season: its record, its games and its players.
struct TVTeamPage: View {
    let id: String
    let season: Int
    @Environment(AppModel.self) private var model
    @State private var picked: Int?
    @State private var showing = Part.schedule

    enum Part: String, CaseIterable {
        case schedule = "Schedule"
        case roster = "Roster"
    }

    private var key: TeamKey { model.teamKey(id, season: picked ?? season) }

    var body: some View {
        let key = key
        let page = model.teamPages[key]
        Group {
            if let page {
                TVPage {
                    header(page)
                    if page.current, !page.roster.isEmpty {
                        Picker("Part", selection: $showing) {
                            ForEach(Part.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 600)
                        .frame(maxWidth: .infinity)
                    }
                    if page.current, !page.roster.isEmpty, showing == .roster {
                        roster(page)
                    } else {
                        schedule(page)
                    }
                }
            } else {
                TVLoading(failed: model.failedTeams.contains(key)) { await model.fetchTeam(key, force: true) }
            }
        }
        .task(id: key) { await model.fetchTeam(key) }
    }

    private func header(_ page: TeamPage) -> some View {
        var bits: [String] = []
        if !page.homeRecord.isEmpty { bits.append("Home \(page.homeRecord)") }
        if !page.roadRecord.isEmpty { bits.append("Away \(page.roadRecord)") }
        if !page.standing.isEmpty { bits.append(page.standing) }
        let latest = max(model.seasonYear, page.season)
        return TVHero(colors: [model.colors(team: id).band]) {
            HStack(alignment: .center, spacing: 50) {
                RemoteImage(page.logo, dark: true).frame(width: 240, height: 240)
                VStack(alignment: .leading, spacing: 12) {
                    Text(page.name).font(.title2.weight(.bold))
                    HStack(alignment: .firstTextBaseline, spacing: 20) {
                        Text(page.record.isEmpty ? page.seasonLabel : page.record).font(.title.weight(.bold)).monospacedDigit()
                        Text(page.record.isEmpty ? page.subtitle : bits.joined(separator: " · ")).font(.callout).foregroundStyle(.secondary)
                    }
                    HStack(spacing: 20) {
                        TVFavoriteButton(item: SearchResult(kind: .team, target: id, name: page.name, image: page.logo))
                        if latest >= TeamPage.firstSeason {
                            Menu {
                                Picker("Season", selection: Binding(get: { page.season }, set: { picked = $0 })) {
                                    ForEach(Array(stride(from: latest, through: TeamPage.firstSeason, by: -1)), id: \.self) { year in
                                        Text(Season.label(year)).tag(year)
                                    }
                                }
                            } label: {
                                Label(Season.label(page.season), systemImage: "calendar")
                            }
                        }
                        // The season's head coaches, each of whom opens his page.
                        ForEach(page.coaches) { coach in
                            NavigationLink(value: Route.coach(coach.code)) {
                                Label(page.coaches.count > 1 ? "\(coach.name) (\(coach.record))" : "Coach \(coach.name)", systemImage: "person.fill")
                            }
                        }
                    }
                    .padding(.top, 8)
                }
                Spacer(minLength: 0)
            }
        }
        .focusSection()
    }

    private func roster(_ page: TeamPage) -> some View {
        TVTable(lead: "Player", columns: ["Pos", "Age"],
                lines: page.roster.map { player in
                    TVLine(id: player.id, rank: player.jersey,
                           mark: .headshot(URL(string: "https://a.espncdn.com/i/headshots/nba/players/full/\(player.id).png")),
                           title: player.name, subtitle: player.injury, values: [player.pos, player.age.map(String.init) ?? ""],
                           route: .player(player.id))
                },
                columnWidth: 140)
            .tvMargins()
    }

    /// The games, by part of the season, the last part first.
    @ViewBuilder private func schedule(_ page: TeamPage) -> some View {
        ForEach(TeamPage.phases.reversed(), id: \.type) { phase in
            let games = page.games.filter { $0.phase == phase.type }
            if !games.isEmpty {
                TVTable(title: phase.label, lead: "Opponent", columns: ["Date", "Result"],
                        lines: games.map { game in
                            let hidden = model.spoils(game.id, date: game.date, state: game.state)
                            return TVLine(id: game.id, mark: .logo(game.opp.logo), title: "\(game.atHome ? "vs" : "@") \(game.opp.name)",
                                          subtitle: game.cupTag ?? game.note,
                                          values: [game.date.map { $0.formatted(.dateTime.day().month(.abbreviated)) } ?? "",
                                                   hidden ? "–" : game.resultText ?? game.date.map { $0.formatted(date: .omitted, time: .shortened) } ?? game.detail],
                                          strong: game.result == "W" && !hidden ? [1] : [], route: .game(game.id))
                        },
                        columnWidth: 240)
                    .tvMargins()
            }
        }
    }
}
