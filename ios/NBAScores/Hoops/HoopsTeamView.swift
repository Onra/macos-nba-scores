import LeagueKit
import NBAKit
import SwiftUI

/// A basketball team outside the NBA, a college's or the WNBA's: its record and its place in its
/// conference, its games (those to come, then those played, the latest first) and its players. The store
/// in the environment is its league's.
struct HoopsTeamView: View {
    let id: String
    @Environment(AppModel.self) private var model
    @Environment(LeagueStore.self) private var store
    @State private var showing = Part.schedule
    /// Every game played shows, and not the latest ones only.
    @State private var allResults = false

    enum Part: String, CaseIterable {
        case schedule = "Schedule"
        case roster = "Roster"
    }

    var body: some View {
        let page = store.teamPages[id]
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
                    LoadingView(failed: store.failedTeams.contains(id)) { await store.fetchTeam(id, force: true) }
                }
            }
            .padding(.horizontal, Theme.margin)
            .padding(.bottom, 24)
        }
        .background(Theme.page)
        .navigationTitle(page?.team.name ?? store.teams[id]?.name ?? "Team")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if let team = page?.team ?? store.teams[id] {
                    FavoriteButton(item: SearchResult(kind: .team, target: id, name: team.name, image: team.logo))
                }
            }
        }
        .refreshable { await store.fetchTeam(id, force: true) }
        .task(id: id) {
            await store.fetchTeam(id)
            await store.college?.fetchPolls()
            if let wnba = store as? WNBAModel, wnba.standings == nil { await wnba.fetchStandings() }
        }
    }

    private func header(_ page: ClubPage) -> some View {
        // "#4 in the AP Top 25 · 1st in Big Ten"
        let rank = store.college?.poll.flatMap { poll in poll.ranks.first { $0.team.id == id }.map { "#\($0.rank) in the \(poll.title)" } }
        // ESPN says nothing of a team's record once its season is over: the WNBA's standings do.
        let line = (store as? WNBAModel)?.standings?.league.first { $0.team.id == id }
        let place = line.map { "\(NHLTeamView.ordinal($0.seed)) in the WNBA, \(String(page.season))" } ?? ""
        return Band(colors: TeamColors(page.team) ?? store.colors(team: id)) {
            HStack(spacing: 16) {
                RemoteImage(page.team.logo, dark: true).frame(width: 76, height: 76)
                VStack(alignment: .leading, spacing: 4) {
                    Text(!page.record.isEmpty ? page.record : line?.record ?? String(page.season))
                        .font(.largeTitle.weight(.bold))
                        .monospacedDigit()
                    Text([rank ?? "", page.standing.isEmpty ? place : page.standing].filter { !$0.isEmpty }.joined(separator: " · "))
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

    // MARK: Schedule

    @ViewBuilder private func schedule(_ page: ClubPage) -> some View {
        let upcoming = page.games.filter { $0.state != "post" }
        let played = Array(page.games.filter { $0.state == "post" }.reversed())
        if !upcoming.isEmpty {
            list("Next games", Array(upcoming.prefix(5)))
        }
        if !played.isEmpty {
            list("Results", allResults ? played : Array(played.prefix(12)))
            if !allResults, played.count > 12 {
                Button("Show all \(played.count) games") { withAnimation(.snappy) { allResults = true } }
                    .font(.subheadline.weight(.medium))
            }
        }
        if upcoming.isEmpty, played.isEmpty {
            Text("No games yet").font(.subheadline).foregroundStyle(.secondary).padding(.top, 28)
        }
    }

    private func list(_ title: String, _ games: [ClubGame]) -> some View {
        VStack(spacing: 10) {
            SectionTitle(title)
            VStack(spacing: 0) {
                ForEach(games) { game in
                    row(game)
                    if game.id != games.last?.id { Divider() }
                }
            }
            .modifier(InsetCard())
        }
    }

    private func row(_ game: ClubGame) -> some View {
        PaneLink(value: store.route(game: game.id)) {
            HStack(spacing: 8) {
                Text(game.atHome ? "vs" : "@").font(.footnote).foregroundStyle(.tertiary).frame(width: 18, alignment: .leading)
                Logo(url: game.opp.logo, size: 24)
                Text(game.opp.shortName ?? game.opp.name).font(.subheadline.weight(.medium)).lineLimit(1)
                Spacer(minLength: 4)
                result(game).lineLimit(1).fixedSize()
            }
            .padding(.vertical, 9)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private func result(_ game: ClubGame) -> some View {
        let state = Game.State(rawValue: game.state) ?? .pre
        if model.spoils(game.id, date: game.date, state: state) {
            Image(systemName: "eye.slash").font(.footnote).foregroundStyle(.tertiary)
        } else if state == .post {
            HStack(spacing: 6) {
                if let date = game.date {
                    Text(NFLDates.short.string(from: date)).font(.caption).monospacedDigit().foregroundStyle(.tertiary)
                }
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
            VStack(alignment: .trailing, spacing: 1) {
                Text(NFLDates.brief.string(from: date)).font(.subheadline).monospacedDigit()
                Text(game.timeValid ? date.formatted(date: .omitted, time: .shortened) : "TBD").font(.caption).monospacedDigit()
            }
            .foregroundStyle(.secondary)
        }
    }

    // MARK: Roster

    @ViewBuilder private func roster(_ page: ClubPage) -> some View {
        let players = page.roster.flatMap(\.players)
        if players.isEmpty {
            Text("No roster yet").font(.subheadline).foregroundStyle(.secondary).padding(.top, 28)
        } else {
            VStack(spacing: 0) {
                ForEach(players) { player in
                    PaneLink(value: store.route(player: player.id)) {
                        HStack(spacing: 10) {
                            Headshot(url: player.headshot, size: 38)
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(player.name).font(.subheadline.weight(.medium)).lineLimit(1)
                                    if !player.jersey.isEmpty { Text("#\(player.jersey)").font(.caption).monospacedDigit().foregroundStyle(.tertiary) }
                                }
                                Text([player.height, player.weight, store.sport.college ? HoopsTeamView.year(player.experience) : HoopsTeamView.seasons(player.experience)].filter { !$0.isEmpty }.joined(separator: " · "))
                                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                            Spacer(minLength: 4)
                            Text(player.pos).font(.footnote.weight(.semibold)).foregroundStyle(.secondary).frame(width: 34, alignment: .trailing)
                        }
                        .padding(.vertical, 7)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    if player.id != players.last?.id { Divider().padding(.leading, 48) }
                }
            }
            .modifier(InsetCard())
        }
    }

    /// The seasons a player has behind her in a league: "Rookie", "5 seasons".
    static func seasons(_ played: Int?) -> String {
        switch played {
        case 0: "Rookie"
        case 1: "1 season"
        case let more? where more > 1: "\(more) seasons"
        default: ""
        }
    }

    /// A player's year at his college, from the seasons he has played: a freshman has played none.
    static func year(_ seasons: Int?) -> String {
        switch seasons {
        case 0: "Freshman"
        case 1: "Sophomore"
        case 2: "Junior"
        case 3: "Senior"
        case let more? where more > 3: "Graduate"
        default: ""
        }
    }
}
