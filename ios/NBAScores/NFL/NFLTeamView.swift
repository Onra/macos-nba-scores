import LeagueKit
import NBAKit
import NFLKit
import SwiftUI

/// A team: its record, its season game by game with the week it rests, and its players.
struct NFLTeamView: View {
    let id: String
    @Environment(AppModel.self) private var model
    @Environment(NFLModel.self) private var nfl
    @State private var showing = Part.schedule

    enum Part: String, CaseIterable {
        case schedule = "Schedule"
        case roster = "Roster"
    }

    var body: some View {
        let page = nfl.teamPages[id]
        ScrollView {
            VStack(spacing: 14) {
                if let page {
                    header(page)
                    if let next = page.next { nextGame(next) }
                    Picker("Part", selection: $showing) {
                        ForEach(Part.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                .labelsHidden()
                    switch showing {
                    case .schedule: schedule(page)
                    case .roster: roster(page)
                    }
                } else {
                    LoadingView(failed: nfl.failedTeams.contains(id)) { await nfl.fetchTeam(id, force: true) }
                }
            }
            .padding(.horizontal, Theme.margin)
            .padding(.bottom, 24)
        }
        .background(Theme.page)
        .navigationTitle(page?.team.name ?? nfl.teams[id]?.name ?? "Team")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if let team = page?.team ?? nfl.teams[id] {
                    FavoriteButton(item: SearchResult(kind: .team, target: id, name: team.name, image: team.logo))
                }
            }
        }
        .refreshable { await nfl.fetchTeam(id, force: true) }
        .task(id: id) { await nfl.fetchTeam(id) }
    }

    private func header(_ page: ClubPage) -> some View {
        Band(colors: TeamColors(page.team) ?? nfl.colors(team: id)) {
            HStack(spacing: 16) {
                RemoteImage(page.team.logo, dark: true).frame(width: 76, height: 76)
                VStack(alignment: .leading, spacing: 4) {
                    Text(page.record.isEmpty ? String(page.season) : page.record)
                        .font(.largeTitle.weight(.bold))
                        .monospacedDigit()
                    Text(details(page))
                        .font(.footnote.weight(.medium))
                        .monospacedDigit()
                        .opacity(0.88)
                    if !page.coach.isEmpty {
                        Text("Coach · \(page.coach)").font(.footnote).opacity(0.88)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(18)
        }
    }

    /// "2nd in NFC North · 5th seed", from the standings when they are had: ESPN's own line names the
    /// conference only.
    private func details(_ page: ClubPage) -> String {
        guard let standings = nfl.standings[nfl.season], let line = standings.line(team: id),
              let division = standings.divisions[id],
              let rank = standings.conferences.flatMap(\.divisions).first(where: { $0.name == division })?.teams.firstIndex(where: { $0.team.id == id })
        else { return page.standing }
        return "\(NFLTeamView.ordinal(rank + 1)) in \(division) · \(NFLTeamView.ordinal(line.seed)) seed"
    }

    static func ordinal(_ number: Int) -> String {
        let suffix = (11...13).contains(number % 100) ? "th" : [1: "st", 2: "nd", 3: "rd"][number % 10] ?? "th"
        return "\(number)\(suffix)"
    }

    private func nextGame(_ game: ClubGame) -> some View {
        PaneLink(value: nfl.route(.game(game.id))) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Caption(game.state == "in" ? "Being played" : "Next game")
                    HStack(spacing: 8) {
                        Text(game.atHome ? "vs" : "@").font(.subheadline).foregroundStyle(.secondary)
                        Logo(url: game.opp.logo, size: 26)
                        Text(game.opp.shortName ?? game.opp.name).font(.headline)
                    }
                }
                Spacer(minLength: 6)
                VStack(alignment: .trailing, spacing: 2) {
                    if let date = game.date {
                        Text(game.timeValid ? date.formatted(date: .omitted, time: .shortened) : "TBD").font(.headline).monospacedDigit()
                        Text("\(NFLDates.brief.string(from: date)) · \(game.weekText)").font(.caption).foregroundStyle(.secondary)
                    }
                }
                Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(.tertiary)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .card()
    }

    // MARK: Schedule

    @ViewBuilder private func schedule(_ page: ClubPage) -> some View {
        let regular = page.games.filter { $0.seasonType == 2 }
        let playoffs = page.games.filter { $0.seasonType == 3 }
        if !playoffs.isEmpty {
            SectionTitle(nfl.college == nil ? "Playoffs" : "Postseason")
            VStack(spacing: 0) {
                ForEach(playoffs) { game in
                    NFLTeamGameRow(game: game)
                    if game.id != playoffs.last?.id { Divider() }
                }
            }
            .modifier(InsetCard())
        }
        if !regular.isEmpty {
            if !playoffs.isEmpty { SectionTitle("Regular season") }
            // The week of rest stands where it falls: before the first game played after it.
            let afterBye = page.bye.flatMap { bye in regular.first { $0.week > bye }?.id }
            VStack(spacing: 0) {
                ForEach(regular) { game in
                    if let bye = page.bye, game.id == afterBye {
                        HStack {
                            Text("\(bye)").font(.footnote).monospacedDigit().foregroundStyle(.secondary).frame(width: 24, alignment: .leading)
                            Text("Bye week").font(.subheadline).foregroundStyle(.secondary)
                            Spacer()
                        }
                        .padding(.vertical, 9)
                        Divider()
                    }
                    NFLTeamGameRow(game: game)
                    if game.id != regular.last?.id { Divider() }
                }
            }
            .modifier(InsetCard())
        } else if playoffs.isEmpty {
            Text("No games yet").font(.subheadline).foregroundStyle(.secondary).padding(.top, 28)
        }
    }

    // MARK: Roster

    @ViewBuilder private func roster(_ page: ClubPage) -> some View {
        if page.roster.isEmpty {
            Text("No roster yet").font(.subheadline).foregroundStyle(.secondary).padding(.top, 28)
        }
        ForEach(page.roster) { group in
            SectionTitle(group.title).padding(.top, 4)
            VStack(spacing: 0) {
                ForEach(group.players) { player in
                    PaneLink(value: nfl.route(.player(player.id))) {
                        HStack(spacing: 10) {
                            Headshot(url: player.headshot, size: 38)
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(player.name).font(.subheadline.weight(.medium)).lineLimit(1)
                                    if !player.jersey.isEmpty { Text("#\(player.jersey)").font(.caption).monospacedDigit().foregroundStyle(.tertiary) }
                                }
                                Text(facts(player)).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                            Spacer(minLength: 4)
                            if !player.injury.isEmpty, player.injury != "Active" {
                                StatusPill(status: player.injury)
                            }
                            Text(player.pos).font(.footnote.weight(.semibold)).foregroundStyle(.secondary).frame(width: 34, alignment: .trailing)
                        }
                        .padding(.vertical, 7)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    if player.id != group.players.last?.id { Divider().padding(.leading, 48) }
                }
            }
            .modifier(InsetCard())
        }
    }

    private func facts(_ player: ClubPlayer) -> String {
        let years = player.experience.map { $0 == 0 ? "Rookie" : $0 == 1 ? "2nd year" : "\(NFLTeamView.ordinal($0 + 1)) year" } ?? ""
        return [player.age.map { "\($0) y" } ?? "", years, player.college].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

/// A game of a team's season: the week, the opponent, and the result or the hour.
struct NFLTeamGameRow: View {
    let game: ClubGame
    @Environment(NFLModel.self) private var nfl
    @Environment(AppModel.self) private var model

    var body: some View {
        PaneLink(value: nfl.route(.game(game.id))) {
            HStack(spacing: 8) {
                Text(game.seasonType == 2 ? "\(game.week)" : "")
                    .font(.footnote)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(width: game.seasonType == 2 ? 24 : 0, alignment: .leading)
                Text(game.atHome ? "vs" : "@").font(.footnote).foregroundStyle(.tertiary).frame(width: 18, alignment: .leading)
                Logo(url: game.opp.logo, size: 24)
                VStack(alignment: .leading, spacing: 1) {
                    Text(game.opp.shortName ?? game.opp.name).font(.subheadline.weight(.medium)).lineLimit(1)
                    if game.seasonType == 3 { Text(game.weekText).font(.caption2).foregroundStyle(.secondary) }
                }
                Spacer(minLength: 4)
                result.lineLimit(1).fixedSize()
            }
            .padding(.vertical, 9)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private var result: some View {
        let state = Game.State(rawValue: game.state) ?? .pre
        if model.spoils(game.id, date: game.date, state: state) {
            Image(systemName: "eye.slash").font(.footnote).foregroundStyle(.tertiary)
        } else if state == .post {
            HStack(spacing: 6) {
                Text("\(game.us)–\(game.them)").font(.subheadline).monospacedDigit()
                    .foregroundStyle(game.result == "W" ? .primary : .secondary)
                Text(game.result)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 20, height: 20)
                    .background(game.result == "W" ? Color.green : game.result == "T" ? Color.gray : Color.red.opacity(0.75), in: .rect(cornerRadius: 6))
            }
        } else if state == .live {
            Text("Live  \(game.us)–\(game.them)").font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(Theme.live)
        } else if let date = game.date {
            VStack(alignment: .trailing, spacing: 1) {
                Text(NFLDates.brief.string(from: date)).font(.subheadline).monospacedDigit()
                Text(game.timeValid ? date.formatted(date: .omitted, time: .shortened) : "TBD").font(.caption).monospacedDigit()
            }
            .foregroundStyle(.secondary)
        }
    }
}
