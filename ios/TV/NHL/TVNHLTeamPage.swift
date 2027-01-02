import LeagueKit
import NBAKit
import NHLKit
import SwiftUI

/// A team of the NHL: its record and its place, its games (those to come, then those played, the
/// latest first) and its players.
struct TVNHLTeamPage: View {
    let id: String
    @Environment(AppModel.self) private var model
    @Environment(NHLModel.self) private var nhl
    @State private var showing = Part.schedule

    enum Part: String, CaseIterable {
        case schedule = "Schedule"
        case roster = "Roster"
    }

    var body: some View {
        Group {
            if let page = nhl.teamPages[id] {
                TVPage {
                    header(page)
                    if !page.roster.isEmpty {
                        Picker("Part", selection: $showing) {
                            ForEach(Part.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 600)
                        .frame(maxWidth: .infinity)
                    }
                    if !page.roster.isEmpty, showing == .roster {
                        roster(page)
                    } else {
                        schedule(page)
                    }
                }
            } else {
                TVLoading(failed: nhl.failedTeams.contains(id)) { await nhl.fetchTeam(id, force: true) }
            }
        }
        .task(id: id) {
            await nhl.fetchTeam(id)
            // The team's place comes from the standings.
            if nhl.standings[nhl.statsSeason] == nil { await nhl.fetchStandings(nhl.statsSeason) }
        }
    }

    private func header(_ page: ClubPage) -> some View {
        let place = nhl.standings[nhl.statsSeason]?.place(team: id)
        let standing = place.map { "\($0.line.points) PTS · \(TVNHL.ordinal($0.rank)) in \($0.division) · \(Season.label(nhl.statsSeason))" } ?? page.standing
        let home = [page.venue, page.city].filter { !$0.isEmpty }.joined(separator: ", ")
        return TVHero(colors: [(TeamColors(page.team) ?? nhl.colors(team: id)).band]) {
            HStack(alignment: .center, spacing: 50) {
                RemoteImage(page.team.logo, dark: true).frame(width: 240, height: 240)
                VStack(alignment: .leading, spacing: 12) {
                    Text(page.team.name).font(.title2.weight(.bold))
                    HStack(alignment: .firstTextBaseline, spacing: 20) {
                        Text(place?.line.record ?? (page.record.isEmpty ? String(page.season) : page.record))
                            .font(.title.weight(.bold)).monospacedDigit()
                        Text(standing).font(.callout).monospacedDigit().foregroundStyle(.secondary)
                    }
                    if !home.isEmpty || !page.coach.isEmpty {
                        Text([home, page.coach.isEmpty ? "" : "Coach \(page.coach)"].filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.callout).foregroundStyle(.secondary)
                    }
                    HStack(spacing: 20) {
                        TVFavoriteButton(item: SearchResult(kind: .team, target: id, name: page.team.name, image: page.team.logo))
                    }
                    .padding(.top, 8)
                }
                Spacer(minLength: 0)
            }
        }
        .focusSection()
    }

    // MARK: Schedule

    /// The games to come, the next first, then those played, the latest first.
    @ViewBuilder private func schedule(_ page: ClubPage) -> some View {
        let upcoming = page.games.filter { $0.state != "post" }
        let played = Array(page.games.filter { $0.state == "post" }.reversed())
        if !upcoming.isEmpty {
            games("Next games", Array(upcoming.prefix(5)), last: "Time")
        }
        if !played.isEmpty {
            games(upcoming.isEmpty ? "\(Season.label(nhl.statsSeason)) season" : "Results", played, last: "Result")
        }
        if upcoming.isEmpty, played.isEmpty {
            TVBlock { Text("No games yet").font(.headline).foregroundStyle(.secondary) }.tvMargins()
        }
    }

    private func games(_ title: String, _ games: [ClubGame], last: String) -> some View {
        TVTable(title: title, lead: "Opponent", columns: ["Date", last],
                lines: games.map { game in
                    let state = Game.State(rawValue: game.state) ?? .pre
                    let hidden = model.spoils(game.id, date: game.date, state: state)
                    return TVLine(id: game.id, mark: .logo(game.opp.logo),
                                  title: "\(game.atHome ? "vs" : "@") \(game.opp.shortName ?? game.opp.name)",
                                  subtitle: game.seasonType == 3 ? "Playoffs" : "",
                                  values: [game.date.map { GameDay.shortLabel(GameDay.eastern($0)) } ?? "", hidden ? "–" : result(game, state: state)],
                                  strong: game.result == "W" && !hidden ? [1] : [], route: .nhl(.game(game.id)))
                },
                columnWidth: 260)
            .tvMargins()
    }

    /// "W 4–2" once it is over, "Live 2–1" while it is played, its hour before.
    private func result(_ game: ClubGame, state: Game.State) -> String {
        switch state {
        case .post: "\(game.result) \(game.us)–\(game.them)"
        case .live: "Live \(game.us)–\(game.them)"
        case .pre: game.date.map { game.timeValid ? $0.formatted(date: .omitted, time: .shortened) : "TBD" } ?? ""
        }
    }

    // MARK: Roster

    /// The players, part by part: the centers, the wings, the defensemen, the goalies. Each opens his page.
    private func roster(_ page: ClubPage) -> some View {
        ForEach(page.roster) { unit in
            TVTable(title: unit.title, lead: "Player", columns: ["Pos", "Age", "Height", "Weight"],
                    lines: unit.players.map { player in
                        TVLine(id: player.id, rank: player.jersey, mark: .headshot(player.headshot ?? TVNHL.headshot(player.id)),
                               title: player.name, subtitle: player.injury == "Active" ? "" : player.injury,
                               values: [player.pos, player.age.map(String.init) ?? "", player.height, player.weight],
                               route: TVNHL.player(player.id))
                    },
                    columnWidth: 170)
                .tvMargins()
        }
    }
}
