import LeagueKit
import NHLKit
import NBAKit
import SwiftUI

/// A team: its record, its games (those to come, then those played, the latest first) and its players.
struct NHLTeamView: View {
    let id: String
    @Environment(AppModel.self) private var model
    @Environment(NHLModel.self) private var nhl
    @State private var showing = Part.schedule
    /// Every game played shows, and not the latest ones only.
    @State private var allResults = false

    enum Part: String, CaseIterable {
        case schedule = "Schedule"
        case roster = "Roster"
    }

    var body: some View {
        let page = nhl.teamPages[id]
        ScrollView {
            LazyVStack(spacing: 14) {
                if let page {
                    header(page)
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
                    LoadingView(failed: nhl.failedTeams.contains(id)) { await nhl.fetchTeam(id, force: true) }
                }
            }
            .padding(.horizontal, Theme.margin)
            .padding(.bottom, 24)
        }
        .background(Theme.page)
        .navigationTitle(page?.team.name ?? nhl.teams[id]?.name ?? "Team")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if let team = page?.team ?? nhl.teams[id] {
                    FavoriteButton(item: SearchResult(kind: .team, target: id, name: team.name, image: team.logo))
                }
            }
        }
        .refreshable { await nhl.fetchTeam(id, force: true) }
        .task(id: id) { await nhl.fetchTeam(id) }
    }

    private func header(_ page: ClubPage) -> some View {
        let place = nhl.standings[nhl.statsSeason]?.place(team: id)
        return Band(colors: TeamColors(page.team) ?? nhl.colors(team: id)) {
            HStack(spacing: 16) {
                RemoteImage(page.team.logo, dark: true).frame(width: 76, height: 76)
                VStack(alignment: .leading, spacing: 4) {
                    Text(place?.line.record ?? (page.record.isEmpty ? String(page.season) : page.record))
                        .font(.largeTitle.weight(.bold))
                        .monospacedDigit()
                    Text(place.map { "\($0.line.points) PTS · \(NHLTeamView.ordinal($0.rank)) in \($0.division) · \(Season.label(nhl.statsSeason))" } ?? page.standing)
                        .font(.footnote.weight(.medium))
                        .monospacedDigit()
                        .opacity(0.88)
                    if !page.venue.isEmpty { Text(page.venue).font(.footnote).opacity(0.88) }
                }
                Spacer(minLength: 0)
            }
            .padding(18)
        }
    }

    static func ordinal(_ number: Int) -> String {
        let suffix = (11...13).contains(number % 100) ? "th" : [1: "st", 2: "nd", 3: "rd"][number % 10] ?? "th"
        return "\(number)\(suffix)"
    }

    // MARK: Schedule

    @ViewBuilder private func schedule(_ page: ClubPage) -> some View {
        let upcoming = page.games.filter { $0.state != "post" }
        let played = Array(page.games.filter { $0.state == "post" }.reversed())
        if !upcoming.isEmpty {
            list("Next games", Array(upcoming.prefix(5)))
        }
        if !played.isEmpty {
            list(upcoming.isEmpty ? "\(Season.label(nhl.statsSeason)) season" : "Results", allResults ? played : Array(played.prefix(12)))
            if !allResults, played.count > 12 {
                Button("All \(played.count) games") { withAnimation(.snappy) { allResults = true } }
                    .buttonStyle(.glass)
            }
        }
        if upcoming.isEmpty, played.isEmpty {
            Text("No games yet").font(.subheadline).foregroundStyle(.secondary).padding(.top, 28)
        }
    }

    private func list(_ title: String, _ games: [ClubGame]) -> some View {
        VStack(spacing: 10) {
            SectionTitle(title)
            LazyVStack(spacing: 0) {
                ForEach(games) { game in
                    NHLTeamGameRow(game: game)
                    if game.id != games.last?.id { Divider() }
                }
            }
            .modifier(InsetCard())
        }
    }

    // MARK: Roster

    @ViewBuilder private func roster(_ page: ClubPage) -> some View {
        if page.roster.isEmpty {
            Text("No roster yet").font(.subheadline).foregroundStyle(.secondary).padding(.top, 28)
        }
        ForEach(page.roster) { unit in
            SectionTitle(unit.title).padding(.top, 4)
            VStack(spacing: 0) {
                ForEach(unit.players) { player in
                    PaneLink(value: Route.nhl(.player(player.id))) {
                        HStack(spacing: 10) {
                            Headshot(url: player.headshot, size: 38)
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(player.name).font(.subheadline.weight(.medium)).lineLimit(1)
                                    if !player.jersey.isEmpty { Text("#\(player.jersey)").font(.caption).monospacedDigit().foregroundStyle(.tertiary) }
                                }
                                Text([player.age.map { "\($0) y" } ?? "", player.height, player.weight].filter { !$0.isEmpty }.joined(separator: " · "))
                                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                            Spacer(minLength: 4)
                            if !player.injury.isEmpty, player.injury != "Active" { StatusPill(status: player.injury) }
                            Text(player.pos).font(.footnote.weight(.semibold)).foregroundStyle(.secondary).frame(width: 34, alignment: .trailing)
                        }
                        .padding(.vertical, 7)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    if player.id != unit.players.last?.id { Divider().padding(.leading, 48) }
                }
            }
            .modifier(InsetCard())
        }
    }
}

/// A game of a team's season: the day, the opponent, and the result or the hour.
struct NHLTeamGameRow: View {
    let game: ClubGame
    @Environment(AppModel.self) private var model

    var body: some View {
        PaneLink(value: Route.nhl(.game(game.id))) {
            HStack(spacing: 8) {
                Text(game.date.map { GameDay.shortLabel(GameDay.eastern($0)) } ?? "")
                    .font(.footnote)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(width: 50, alignment: .leading)
                Text(game.atHome ? "vs" : "@").font(.footnote).foregroundStyle(.tertiary).frame(width: 18, alignment: .leading)
                Logo(url: game.opp.logo, size: 24)
                Text(game.opp.shortName ?? game.opp.name).font(.subheadline.weight(.medium)).lineLimit(1)
                if game.seasonType == 3 { Text("Playoffs").font(.caption2).foregroundStyle(.secondary) }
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
                    .background(game.result == "W" ? Color.green : Color.red.opacity(0.75), in: .rect(cornerRadius: 6))
            }
        } else if state == .live {
            Text("Live  \(game.us)–\(game.them)").font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(Theme.live)
        } else if let date = game.date {
            Text(game.timeValid ? date.formatted(date: .omitted, time: .shortened) : "TBD")
                .font(.subheadline).monospacedDigit().foregroundStyle(.secondary)
        }
    }
}
