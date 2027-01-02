import LeagueKit
import MLBKit
import NBAKit
import SwiftUI

/// A team of baseball: its record and its place, its games (those to come, then those played, the
/// latest first) and its players by position.
struct TVMLBTeamPage: View {
    let id: String
    @Environment(AppModel.self) private var model
    @Environment(MLBModel.self) private var mlb
    @State private var showing = Part.schedule
    /// Every game played shows, and not the latest ones only.
    @State private var allResults = false

    enum Part: String, CaseIterable {
        case schedule = "Schedule"
        case roster = "Roster"
    }

    /// How many results show until all of them are asked for.
    private static let latest = 12

    var body: some View {
        let page = mlb.teamPages[id]
        Group {
            if let page {
                TVPage {
                    header(page)
                    Picker("Part", selection: $showing) {
                        ForEach(Part.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 600)
                    .frame(maxWidth: .infinity)
                    .focusSection()
                    switch showing {
                    case .schedule: schedule(page)
                    case .roster: roster(page)
                    }
                }
            } else {
                TVLoading(failed: mlb.failedTeams.contains(id)) { await mlb.fetchTeam(id, force: true) }
            }
        }
        .task(id: id) {
            await mlb.fetchTeam(id)
            // The team's place in its division comes from the standings.
            if mlb.standings[mlb.statsSeason] == nil { await mlb.fetchStandings(mlb.statsSeason) }
        }
    }

    private func header(_ page: ClubPage) -> some View {
        let place = mlb.standings[mlb.statsSeason]?.place(team: id)
        let record = place?.line.record ?? (page.record.isEmpty ? String(page.season) : page.record)
        let standing = place.map { "\(MLBBox.ordinal($0.rank)) in \($0.division) · \(mlb.statsSeason)" } ?? page.standing
        var bits = [standing]
        if let line = place?.line {
            if !line.home.isEmpty { bits.append("Home \(line.home)") }
            if !line.road.isEmpty { bits.append("Away \(line.road)") }
        }
        return TVHero(colors: [(TeamColors(page.team) ?? mlb.colors(team: id)).band]) {
            HStack(alignment: .center, spacing: 50) {
                RemoteImage(page.team.logo, dark: true).frame(width: 240, height: 240)
                VStack(alignment: .leading, spacing: 12) {
                    Text(page.team.name).font(.title2.weight(.bold))
                    HStack(alignment: .firstTextBaseline, spacing: 20) {
                        Text(record).font(.title.weight(.bold)).monospacedDigit()
                        Text(bits.filter { !$0.isEmpty }.joined(separator: " · ")).font(.callout).monospacedDigit().foregroundStyle(.secondary)
                    }
                    let home = [page.venue, page.city].filter { !$0.isEmpty }.joined(separator: ", ")
                    if !home.isEmpty { Text(home).font(.callout).foregroundStyle(.secondary) }
                    HStack(spacing: 20) {
                        if model.sport == .mlb {
                            TVFavoriteButton(item: SearchResult(kind: .team, target: id, name: page.team.name, image: page.team.logo))
                        }
                        if let next = page.next {
                            NavigationLink(value: Route.mlb(.game(next.id))) {
                                Label(next.state == "in" ? "Live game" : "Next game", systemImage: next.state == "in" ? "dot.radiowaves.left.and.right" : "calendar")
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

    // MARK: Schedule

    @ViewBuilder private func schedule(_ page: ClubPage) -> some View {
        let upcoming = page.games.filter { $0.state != "post" }
        let played = Array(page.games.filter { $0.state == "post" }.reversed())
        if !upcoming.isEmpty {
            games("Next games", Array(upcoming.prefix(5)), column: "Time")
        }
        if !played.isEmpty {
            games(upcoming.isEmpty ? "\(String(page.season)) season" : "Results",
                  allResults ? played : Array(played.prefix(TVMLBTeamPage.latest)), column: "Result")
            if !allResults, played.count > TVMLBTeamPage.latest {
                Button("All \(played.count) games") { allResults = true }
                    .frame(maxWidth: .infinity)
                    .focusSection()
            }
        }
        if upcoming.isEmpty, played.isEmpty {
            TVBlock { Text("No games yet").font(.headline).foregroundStyle(.secondary) }.tvMargins()
        }
    }

    private func games(_ title: String, _ games: [ClubGame], column: String) -> some View {
        TVTable(title: title, lead: "Opponent", columns: ["Date", "", column],
                lines: games.map { game in
                    let end = result(game)
                    return TVLine(id: game.id, mark: .logo(game.opp.logo), title: "\(game.atHome ? "vs" : "@") \(game.opp.shortName ?? game.opp.name)",
                                  subtitle: game.seasonType == 3 ? "Playoffs" : "",
                                  values: [game.date.map { GameDay.shortLabel(GameDay.eastern($0)) } ?? "", end.mark, end.text],
                                  strong: end.mark == "W" ? [1, 2] : [], route: .mlb(.game(game.id)))
                },
                columnWidth: 220)
            .tvMargins()
    }

    /// What a game's line ends on: the win or the loss and the score, the score so far, or the hour.
    private func result(_ game: ClubGame) -> (mark: String, text: String) {
        let state = Game.State(rawValue: game.state) ?? .pre
        if model.spoils(game.id, date: game.date, state: state) { return ("", "–") }
        switch state {
        // A game with no winner was not played: baseball has no ties.
        case .post: return game.us == game.them ? ("", "Postponed") : (game.result, "\(game.us)–\(game.them)")
        case .live: return ("Live", "\(game.us)–\(game.them)")
        case .pre:
            guard let date = game.date else { return ("", "") }
            return (game.network, game.timeValid ? date.formatted(date: .omitted, time: .shortened) : "TBD")
        }
    }

    // MARK: Roster

    @ViewBuilder private func roster(_ page: ClubPage) -> some View {
        if page.roster.isEmpty {
            TVBlock { Text("No roster yet").font(.headline).foregroundStyle(.secondary) }.tvMargins()
        }
        ForEach(page.roster) { unit in
            TVTable(title: unit.title, lead: "Player", columns: ["Pos", "Age", "Height", "Weight"],
                    lines: unit.players.map { player in
                        TVLine(id: player.id, rank: player.jersey, mark: .headshot(player.headshot), title: player.name,
                               subtitle: player.injury == "Active" ? "" : player.injury,
                               values: [player.pos, player.age.map(String.init) ?? "", player.height, player.weight],
                               strong: [0], route: TVMLB.player(player.id))
                    },
                    columnWidth: 170)
                .tvMargins()
        }
    }
}
