import HoopsKit
import LeagueKit
import NBAKit
import SwiftUI

/// A basketball team outside the NBA, a college's or the WNBA's: its record and its place, its games
/// (those to come, then those played, the latest first) and its players.
struct TVHoopsTeamPage: View {
    let id: String
    @Environment(AppModel.self) private var model
    @Environment(HoopsModel.self) private var hoops
    @State private var showing = Part.schedule
    /// Every game played shows, and not the latest ones only.
    @State private var allResults = false

    enum Part: String, CaseIterable {
        case schedule = "Schedule"
        case roster = "Roster"
    }

    /// The results listed until all of them are asked for.
    private static let latest = 12

    var body: some View {
        let page = hoops.teamPages[id]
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
                    switch showing {
                    case .schedule: schedule(page)
                    case .roster: roster(page)
                    }
                }
            } else {
                TVLoading(failed: hoops.failedTeams.contains(id)) { await hoops.fetchTeam(id, force: true) }
            }
        }
        .task(id: id) {
            await hoops.fetchTeam(id)
            await hoops.college?.fetchPolls()
            if let wnba = hoops as? WNBAModel, wnba.standings == nil { await wnba.fetchStandings() }
        }
    }

    private func header(_ page: ClubPage) -> some View {
        // "#4 in the AP Top 25"
        let rank = hoops.college?.poll.flatMap { poll in poll.ranks.first { $0.team.id == id }.map { "#\($0.rank) in the \(poll.title)" } }
        // ESPN says nothing of a team's record once its season is over: the WNBA's standings do.
        let line = (hoops as? WNBAModel)?.standings?.league.first { $0.team.id == id }
        let place = line.map { "\(NHLTeamView.ordinal($0.seed)) in the WNBA, \(String(page.season))" } ?? ""
        let record = !page.record.isEmpty ? page.record : line?.record ?? String(page.season)
        let standing = [rank ?? "", page.standing.isEmpty ? place : page.standing].filter { !$0.isEmpty }.joined(separator: " · ")
        let about = [page.coach.isEmpty ? "" : "Coach \(page.coach)", page.venue, page.city].filter { !$0.isEmpty }.joined(separator: " · ")
        return TVHero(colors: [(TeamColors(page.team) ?? hoops.colors(team: id)).band]) {
            HStack(alignment: .center, spacing: 50) {
                RemoteImage(page.team.logo, dark: true).frame(width: 240, height: 240)
                VStack(alignment: .leading, spacing: 12) {
                    Text(page.team.name).font(.title2.weight(.bold)).lineLimit(1).minimumScaleFactor(0.7)
                    HStack(alignment: .firstTextBaseline, spacing: 20) {
                        Text(record).font(.title.weight(.bold)).monospacedDigit()
                        Text(standing).font(.callout).foregroundStyle(.secondary)
                    }
                    if !about.isEmpty { Text(about).font(.callout).foregroundStyle(.secondary) }
                    HStack(spacing: 20) {
                        // The favourites kept are those of the sport on screen.
                        if model.sport == hoops.sport {
                            TVFavoriteButton(item: SearchResult(kind: .team, target: id, name: page.team.name, image: page.team.logo))
                        }
                        if let next = page.next {
                            NavigationLink(value: hoops.route(.game(next.id))) {
                                Label(next.state == "in" ? "Live \(next.atHome ? "vs" : "@") \(next.opp.abbr)" : "Next: \(next.atHome ? "vs" : "@") \(next.opp.abbr)",
                                      systemImage: next.state == "in" ? "dot.radiowaves.left.and.right" : "sportscourt")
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
            TVTable(title: "Next games", lead: "Opponent", columns: ["Date", "Tip-off"],
                    lines: upcoming.prefix(5).map { line($0) }, columnWidth: 280)
                .tvMargins()
        }
        if !played.isEmpty {
            TVTable(title: "Results", lead: "Opponent", columns: ["Date", "Score"],
                    lines: (allResults ? played : Array(played.prefix(TVHoopsTeamPage.latest))).map { line($0) }, columnWidth: 280)
                .tvMargins()
            if !allResults, played.count > TVHoopsTeamPage.latest {
                Button("Show all \(played.count) games") { allResults = true }
                    .frame(maxWidth: .infinity)
            }
        }
        if upcoming.isEmpty, played.isEmpty {
            TVBlock { Text("No games yet").font(.headline).foregroundStyle(.secondary) }.tvMargins()
        }
    }

    /// A game of the team's season: the opponent, the day, and its score or its time.
    private func line(_ game: ClubGame) -> TVLine {
        let state = Game.State(rawValue: game.state) ?? .pre
        let hidden = model.spoils(game.id, date: game.date, state: state)
        let day = game.date.map { $0.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)) } ?? ""
        let what: String = if hidden {
            "Hidden"
        } else if state == .post {
            "\(game.result) \(game.us)–\(game.them)"
        } else if state == .live {
            "Live \(game.us)–\(game.them)"
        } else {
            game.timeValid ? game.date.map { $0.formatted(date: .omitted, time: .shortened) } ?? "" : "TBD"
        }
        return TVLine(id: game.id, mark: .logo(game.opp.logo), title: "\(game.atHome ? "vs" : "@") \(game.opp.shortName ?? game.opp.name)",
                      subtitle: state == .post ? "" : game.network,
                      values: [day, what], strong: !hidden && (game.result == "W" || state == .live) ? [1] : [],
                      dim: !hidden && game.result == "L", route: hoops.route(.game(game.id)))
    }

    // MARK: Roster

    @ViewBuilder private func roster(_ page: ClubPage) -> some View {
        let players = page.roster.flatMap(\.players)
        let college = hoops.sport.college
        if players.isEmpty {
            TVBlock { Text("No roster yet").font(.headline).foregroundStyle(.secondary) }.tvMargins()
        } else {
            TVTable(lead: "Player", columns: ["Pos", "Height", "Weight", college ? "Class" : "Experience"],
                    lines: players.map { player in
                        TVLine(id: player.id, rank: player.jersey, mark: .headshot(player.headshot), title: player.name,
                               subtitle: [player.injury, college ? "" : player.college].filter { !$0.isEmpty }.joined(separator: " · "),
                               values: [player.pos, player.height, player.weight,
                                        college ? HoopsTeamView.year(player.experience) : HoopsTeamView.seasons(player.experience)],
                               route: hoops.route(.player(player.id)))
                    },
                    columnWidth: 200)
                .tvMargins()
        }
    }
}
