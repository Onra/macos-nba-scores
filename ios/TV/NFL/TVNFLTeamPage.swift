import LeagueKit
import NBAKit
import NFLKit
import SwiftUI

/// A team of the NFL or a college: its record, its season game by game with the week it rests, and its
/// players unit by unit.
struct TVNFLTeamPage: View {
    let id: String
    @Environment(AppModel.self) private var model
    @Environment(NFLModel.self) private var nfl
    @State private var showing = Part.schedule

    enum Part: String, CaseIterable {
        case schedule = "Schedule"
        case roster = "Roster"
    }

    var body: some View {
        Group {
            if let page = nfl.teamPages[id] {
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
                TVLoading(failed: nfl.failedTeams.contains(id)) { await nfl.fetchTeam(id, force: true) }
            }
        }
        .task(id: id) { await nfl.fetchTeam(id) }
    }

    // MARK: The top

    private func header(_ page: ClubPage) -> some View {
        let colors = TeamColors(page.team) ?? nfl.colors(team: id)
        let facts = [details(page), page.coach.isEmpty ? "" : "Coach \(page.coach)", page.venue].filter { !$0.isEmpty }
        return TVHero(colors: [colors.band]) {
            HStack(alignment: .center, spacing: 50) {
                RemoteImage(page.team.logo, dark: true).frame(width: 240, height: 240)
                VStack(alignment: .leading, spacing: 12) {
                    Text(page.team.name).font(.title2.weight(.bold)).lineLimit(1).minimumScaleFactor(0.7)
                    HStack(alignment: .firstTextBaseline, spacing: 20) {
                        Text(page.record.isEmpty ? String(page.season) : page.record).font(.title.weight(.bold)).monospacedDigit()
                        Text(facts.joined(separator: " · ")).font(.callout).foregroundStyle(.secondary)
                    }
                    HStack(spacing: 20) {
                        // The favourites are those of the sport on screen.
                        if model.sport == nfl.sport {
                            TVFavoriteButton(item: SearchResult(kind: .team, target: id, name: page.team.name, image: page.team.logo))
                        }
                        if let next = page.next {
                            NavigationLink(value: nfl.route(.game(next.id))) {
                                Label(nextText(next), systemImage: next.state == "in" ? "dot.radiowaves.left.and.right" : "calendar")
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

    /// "2nd in NFC North · 5th seed", from the standings when they are had: ESPN's own line names the
    /// conference only.
    private func details(_ page: ClubPage) -> String {
        guard let standings = nfl.standings[nfl.season], let line = standings.line(team: id),
              let division = standings.divisions[id],
              let rank = standings.conferences.flatMap(\.divisions).first(where: { $0.name == division })?.teams.firstIndex(where: { $0.team.id == id })
        else { return page.standing }
        return "\(TVNFL.ordinal(rank + 1)) in \(division) · \(TVNFL.ordinal(line.seed)) seed"
    }

    /// "Next: vs Bears · Sun 3 Jan · 19:00"
    private func nextText(_ game: ClubGame) -> String {
        let opponent = "\(game.atHome ? "vs" : "@") \(game.opp.shortName ?? game.opp.name)"
        guard game.state != "in" else { return "Live: \(opponent)" }
        let day = game.date.map { NFLDates.brief.string(from: $0) } ?? ""
        let hour = game.date.map { game.timeValid ? $0.formatted(date: .omitted, time: .shortened) : "TBD" } ?? ""
        return (["Next: \(opponent)", day, hour]).filter { !$0.isEmpty }.joined(separator: " · ")
    }

    // MARK: Schedule

    @ViewBuilder private func schedule(_ page: ClubPage) -> some View {
        let regular = page.games.filter { $0.seasonType == 2 }
        let playoffs = page.games.filter { $0.seasonType == 3 }
        if !playoffs.isEmpty {
            TVTable(title: nfl.college == nil ? "Playoffs" : "Postseason", lead: "Opponent", columns: ["Date", "Result"],
                    lines: playoffs.map(line), columnWidth: 260)
                .tvMargins()
        }
        if !regular.isEmpty {
            TVTable(title: "Regular season", lead: "Week · Opponent", columns: ["Date", "Result"],
                    lines: weeks(regular, bye: page.bye), columnWidth: 260)
                .tvMargins()
        } else if playoffs.isEmpty {
            TVNFLNote(text: "No games yet").tvMargins()
        }
    }

    /// The games of the regular season, with the week of rest where it falls: before the first game
    /// played after it.
    private func weeks(_ games: [ClubGame], bye: Int?) -> [TVLine] {
        let afterBye = bye.flatMap { bye in games.first { $0.week > bye }?.id }
        return games.flatMap { game -> [TVLine] in
            if let bye, game.id == afterBye {
                return [TVLine(id: "bye", rank: "\(bye)", title: "Bye week", dim: true), line(game)]
            }
            return [line(game)]
        }
    }

    /// A game of the season: the week, the opponent, the day, and the result or the hour.
    private func line(_ game: ClubGame) -> TVLine {
        let state = Game.State(rawValue: game.state) ?? .pre
        let hidden = model.spoils(game.id, date: game.date, state: state)
        let result: String = if hidden {
            "–"
        } else {
            switch state {
            case .post: "\(game.result) \(game.us)–\(game.them)"
            case .live: "Live \(game.us)–\(game.them)"
            case .pre: game.date.map { game.timeValid ? $0.formatted(date: .omitted, time: .shortened) : "TBD" } ?? ""
            }
        }
        let subtitle = game.seasonType == 3 ? game.weekText : state == .pre ? game.network : ""
        return TVLine(id: game.id, rank: game.seasonType == 2 ? "\(game.week)" : "", mark: .logo(game.opp.logo),
                      title: "\(game.atHome ? "vs" : "@") \(game.opp.shortName ?? game.opp.name)", subtitle: subtitle,
                      values: [game.date.map { NFLDates.brief.string(from: $0) } ?? "", result],
                      strong: !hidden && state == .post && game.result == "W" ? [1] : [],
                      route: nfl.route(.game(game.id)))
    }

    // MARK: Roster

    @ViewBuilder private func roster(_ page: ClubPage) -> some View {
        if page.roster.isEmpty {
            TVNFLNote(text: "No roster yet").tvMargins()
        }
        ForEach(page.roster) { unit in
            TVTable(title: unit.title, lead: "Player", columns: ["Pos", "Age", "Ht", "Wt", "Exp"],
                    lines: unit.players.map { player in
                        TVLine(id: player.id, rank: player.jersey, mark: .headshot(player.headshot), title: player.name,
                               subtitle: [player.injury == "Active" ? "" : player.injury, player.college].filter { !$0.isEmpty }.joined(separator: " · "),
                               values: [player.pos, player.age.map(String.init) ?? "", player.height, player.weight,
                                        player.experience.map { $0 == 0 ? "R" : "\($0)" } ?? ""],
                               route: nfl.route(.player(player.id)))
                    },
                    columnWidth: 150)
                .tvMargins()
        }
    }
}
