import LeagueKit
import NBAKit
import SoccerKit
import SwiftUI

/// A club in the Champions League: where it stands in the league phase, its matches of the season
/// (those to come, then those played, the latest first) and its players, line by line.
struct TVSoccerTeamPage: View {
    let id: String
    @Environment(AppModel.self) private var model
    @Environment(SoccerModel.self) private var ucl
    @State private var showing = Part.matches

    enum Part: String, CaseIterable {
        case matches = "Matches"
        case squad = "Squad"
    }

    var body: some View {
        Group {
            if let squad = ucl.squads[id] {
                let line = ucl.tables[ucl.season]?.first { $0.team.id == id }
                TVPage {
                    header(squad, line: line)
                    Picker("Part", selection: $showing) {
                        ForEach(Part.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 600)
                    .frame(maxWidth: .infinity)
                    switch showing {
                    case .matches:
                        if let line { standing(line) }
                        matches
                    case .squad:
                        players(squad)
                    }
                }
            } else {
                TVLoading(failed: ucl.failedSquads.contains(id)) { await ucl.fetchSquad(id, force: true) }
            }
        }
        .task(id: id) {
            await ucl.fetchSquad(id)
            await ucl.fetchSeason(ucl.season)
        }
    }

    private func header(_ squad: Squad, line: TableLine?) -> some View {
        let place: String = if let line {
            "\(TVSoccer.ordinal(line.rank)) in the league phase · \(line.points) pts"
        } else if ucl.season > 0 {
            "Not in the \(SoccerModel.label(ucl.season)) league phase"
        } else {
            ""
        }
        return TVHero(colors: [TVSoccer.colors(squad.team, ucl).band]) {
            HStack(alignment: .center, spacing: 50) {
                RemoteImage(squad.team.logo, dark: true).frame(width: 240, height: 240)
                VStack(alignment: .leading, spacing: 12) {
                    Text(squad.team.name).font(.title.weight(.bold)).lineLimit(2).minimumScaleFactor(0.7)
                    if !place.isEmpty { Text(place).font(.headline).monospacedDigit() }
                    if !squad.coach.isEmpty { Text("Coach · \(squad.coach)").font(.callout).foregroundStyle(.secondary) }
                    HStack(spacing: 20) {
                        if model.sport == .ucl {
                            TVFavoriteButton(item: SearchResult(kind: .team, target: id, name: squad.team.name, image: squad.team.logo))
                        }
                        NavigationLink(value: TVPlace.tables(.ucl)) {
                            Label("Standings", systemImage: "list.number")
                        }
                    }
                    .padding(.top, 8)
                }
                Spacer(minLength: 0)
            }
        }
        .focusSection()
    }

    /// The club's line of the league phase, in large figures.
    private func standing(_ line: TableLine) -> some View {
        TVFigures(items: [
            ("Points", "\(line.points)", 0), ("Played", "\(line.played)", 0), ("Won", "\(line.wins)", 0), ("Drawn", "\(line.draws)", 0),
            ("Lost", "\(line.losses)", 0), ("Goals for", "\(line.goalsFor)", 0), ("Against", "\(line.goalsAgainst)", 0),
            ("Difference", line.difference, 0),
        ])
        .tvMargins()
    }

    // MARK: Matches

    @ViewBuilder private var matches: some View {
        if let season = ucl.seasons[ucl.season] {
            let own = season.filter { $0.home.team.id == id || $0.away.team.id == id }
            let upcoming = own.filter { !$0.over }
            let played = Array(own.filter(\.over).reversed())
            if !upcoming.isEmpty {
                TVTable(title: "Next matches", lead: "Opponent", columns: ["Date", "Kick-off"], lines: upcoming.map(fixture), columnWidth: 260)
                    .tvMargins()
            }
            if !played.isEmpty {
                TVTable(title: "Results", lead: "Opponent", columns: ["Date", "Score", ""], lines: played.map(result), columnWidth: 220)
                    .tvMargins()
            }
            if own.isEmpty {
                TVSoccerNote(text: "No match in the Champions League this season", symbol: "calendar")
            }
        } else {
            TVLoading(failed: ucl.failedSeasons.contains(ucl.season)) { await ucl.fetchSeason(ucl.season, force: true) }
        }
    }

    /// The start of a line of a match: the opponent, and the round in a tie.
    private func line(_ match: Match) -> TVLine {
        let atHome = match.home.team.id == id
        let opp = atHome ? match.away.team : match.home.team
        return TVLine(id: match.id, mark: .logo(opp.logo), title: "\(atHome ? "vs" : "@") \(TVSoccer.name(opp))",
                      subtitle: match.round.knockout ? match.stage : "", route: .ucl(.match(match.id)))
    }

    /// The club's goals first, whichever side it plays on.
    private func score(_ match: Match) -> String {
        let atHome = match.home.team.id == id
        let us = atHome ? match.home : match.away, them = atHome ? match.away : match.home
        let score = "\(us.score ?? 0)–\(them.score ?? 0)"
        return match.onPenalties ? "\(score) (\(us.shootout ?? 0)–\(them.shootout ?? 0) p)" : score
    }

    /// A match to come, or the one being played.
    private func fixture(_ match: Match) -> TVLine {
        var line = line(match)
        let day = match.date.map { NFLDates.brief.string(from: $0) } ?? ""
        if match.live {
            line.values = [day, model.spoils(match.game) ? "Live" : "\(match.detail)  \(score(match))"]
            line.strong = [1]
        } else {
            line.values = [day, match.timeValid ? match.date.map { $0.formatted(date: .omitted, time: .shortened) } ?? "TBD" : "TBD"]
        }
        return line
    }

    /// A match played: its score and what it was for the club, unless the result is kept hidden.
    private func result(_ match: Match) -> TVLine {
        var line = line(match)
        let hidden = model.spoils(match.game)
        let letter = match.result(for: id)
        line.values = [TVSoccer.day(match.date), hidden ? "–" : score(match), hidden ? "" : letter]
        line.strong = !hidden && letter == "W" ? [1, 2] : []
        return line
    }

    // MARK: Squad

    /// The players, a table a line of the team, in two columns over the width of the screen.
    @ViewBuilder private func players(_ squad: Squad) -> some View {
        if squad.lines.isEmpty {
            TVSoccerNote(text: "No squad yet", symbol: "person.3")
        } else {
            let half = (squad.lines.count + 1) / 2
            HStack(alignment: .top, spacing: TVLayout.gap) {
                column(Array(squad.lines.prefix(half)))
                column(Array(squad.lines.dropFirst(half)))
            }
            .tvMargins()
        }
    }

    private func column(_ lines: [SquadLine]) -> some View {
        VStack(spacing: TVLayout.gap) {
            ForEach(lines) { line in
                TVTable(title: line.title, lead: "Player", columns: ["Age"],
                        lines: line.players.map { player in
                            TVLine(id: player.id, rank: player.jersey, mark: .logo(player.flag), title: player.name, subtitle: player.country,
                                   values: [player.age.map(String.init) ?? ""], route: player.id.isEmpty ? nil : .ucl(.player(player.id)))
                        },
                        columnWidth: 100)
            }
        }
        .frame(maxWidth: .infinity)
    }
}
