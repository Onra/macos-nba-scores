import NBAKit
import SwiftUI

/// A team's page: its record, its coach, its roster and the games of a season.
struct TeamView: View {
    let id: String
    /// The season the page opens on, by the year it ends; 0 for the current one.
    let season: Int
    @Environment(AppModel.self) private var model
    /// The season picked in the menu, once one is.
    @State private var picked: Int?
    @State private var showing = Section.schedule
    /// Every game to come shows, not only the next ones.
    @State private var allUpcoming = false

    enum Section: String, CaseIterable {
        case schedule = "Schedule"
        case roster = "Roster"
    }

    private var key: TeamKey { model.teamKey(id, season: picked ?? season) }

    var body: some View {
        let key = key
        let page = model.teamPages[key]
        ScrollView {
            if let page {
                LazyVStack(spacing: 16) {
                    header(page)
                    if page.current, !page.roster.isEmpty {
                        Picker("Section", selection: $showing) {
                            ForEach(Section.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }
                        .pickerStyle(.segmented)
                .labelsHidden()
                    }
                    if page.current, !page.roster.isEmpty, showing == .roster {
                        roster(page)
                    } else if page.current {
                        current(page)
                    } else {
                        past(page)
                    }
                }
                .padding(.horizontal, Theme.margin)
                .padding(.bottom, 24)
            } else {
                LoadingView(failed: model.failedTeams.contains(key)) { await model.fetchTeam(key, force: true) }
            }
        }
        .background(Theme.page)
        .navigationTitle(model.teams[id]?.shortName ?? page?.name ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { seasonMenu(page) }
            #if !os(tvOS)
            ToolbarSpacer(.fixed, placement: .topBarTrailing)
            #endif
            ToolbarItem(placement: .topBarTrailing) {
                FavoriteButton(item: SearchResult(kind: .team, target: id, name: page?.name ?? model.teams[id]?.name ?? "",
                                                  image: page?.logo ?? model.teams[id]?.logo))
            }
        }
        .refreshable { await model.fetchTeam(key, force: true) }
        .task(id: key) { await model.fetchTeam(key) }
    }

    // MARK: Header

    private func header(_ page: TeamPage) -> some View {
        Band(colors: model.colors(team: id)) {
            HStack(spacing: 16) {
                RemoteImage(page.logo, dark: true).frame(width: 76, height: 76)
                VStack(alignment: .leading, spacing: 4) {
                    Text(page.record.isEmpty ? page.seasonLabel : page.record)
                        .font(.largeTitle.weight(.bold))
                        .monospacedDigit()
                    Text(details(page))
                        .font(.footnote.weight(.medium))
                        .monospacedDigit()
                        .opacity(0.88)
                    coaches(page)
                }
                Spacer(minLength: 0)
            }
            .padding(18)
        }
    }

    /// Under the record: "Home 33-8 · Away 28-13 · 1st in Pacific Division"
    private func details(_ page: TeamPage) -> String {
        guard !page.record.isEmpty else { return page.subtitle }
        var bits: [String] = []
        if !page.homeRecord.isEmpty { bits.append("Home \(page.homeRecord)") }
        if !page.roadRecord.isEmpty { bits.append("Away \(page.roadRecord)") }
        if !page.standing.isEmpty { bits.append(page.standing) }
        return bits.joined(separator: " · ")
    }

    /// The season's head coaches, each of whom opens his page; with their record when there were several.
    @ViewBuilder private func coaches(_ page: TeamPage) -> some View {
        if !page.coaches.isEmpty {
            Flow(spacing: 6, lineSpacing: 5) {
                ForEach(page.coaches) { coach in
                    PaneLink(value: Route.coach(coach.code)) {
                        HStack(spacing: 4) {
                            Text(page.coaches.count > 1 ? "\(coach.name) (\(coach.record))" : "Coach \(coach.name)")
                            Image(systemName: "chevron.right").font(.system(size: 8, weight: .bold)).opacity(0.7)
                        }
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(.white.opacity(0.18), in: .capsule)
                    }
                    .buttonStyle(.flat)
                }
            }
            .padding(.top, 3)
        } else if !page.coach.isEmpty {
            Text("Coach \(page.coach)").font(.footnote).opacity(0.75)
        }
    }

    /// Every season back to 1992-93, the first one ESPN has whole.
    private func seasonMenu(_ page: TeamPage?) -> some View {
        let latest = max(model.seasonYear, page?.season ?? 0)
        let current = page?.season ?? (key.season > 0 ? key.season : latest)
        return Menu {
            if latest >= TeamPage.firstSeason {
                Picker("Season", selection: Binding(get: { current }, set: { picked = $0 })) {
                    ForEach(Array(stride(from: latest, through: TeamPage.firstSeason, by: -1)), id: \.self) { year in
                        Text(Season.label(year)).tag(year)
                    }
                }
            }
        } label: {
            Text(current > 0 ? Season.label(current) : "Season").font(.subheadline.weight(.semibold)).monospacedDigit()
        }
    }

    // MARK: Roster

    private func roster(_ page: TeamPage) -> some View {
        Rows(page.roster) { player in
            PaneLink(value: Route.player(player.id)) {
                HStack(spacing: 10) {
                    Headshot(url: URL(string: "https://a.espncdn.com/i/headshots/nba/players/full/\(player.id).png"), size: 38)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(player.name).font(.subheadline.weight(.medium)).lineLimit(1)
                        Text([player.jersey.isEmpty ? "" : "#\(player.jersey)", player.pos, player.age.map { "\($0) yo" } ?? ""]
                            .filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 4)
                    if !player.injury.isEmpty {
                        Text(player.injury).font(.caption.weight(.medium)).foregroundStyle(.red).lineLimit(1)
                    }
                    Image(systemName: "chevron.right").font(.caption2.weight(.bold)).foregroundStyle(.tertiary)
                }
                .padding(.vertical, 7)
                .contentShape(.rect)
            }
            .buttonStyle(.flat)
        }
        .modifier(InsetCard())
    }

    // MARK: Schedule

    /// The season being played: the games to come, the next one first, then the results, the latest first.
    @ViewBuilder private func current(_ page: TeamPage) -> some View {
        let upcoming = page.games.filter { $0.state != .post }
        let results = Array(page.games.filter { $0.state == .post }.reversed())
        if page.games.isEmpty {
            ContentUnavailableView("No games this season", systemImage: "calendar")
        }
        if !upcoming.isEmpty {
            let shown = allUpcoming ? upcoming : Array(upcoming.prefix(4))
            games("Upcoming", shown) {
                if upcoming.count > shown.count {
                    Divider()
                    Button("Show all \(upcoming.count) games") { withAnimation { allUpcoming = true } }
                        .font(.subheadline.weight(.medium))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                }
            }
        }
        if !results.isEmpty { games("Results", results) {} }
    }

    /// A past season, from its first game to its last.
    @ViewBuilder private func past(_ page: TeamPage) -> some View {
        if page.games.isEmpty {
            ContentUnavailableView("No games this season", systemImage: "calendar")
        }
        ForEach(TeamPage.phases, id: \.type) { phase in
            let list = page.games.filter { $0.phase == phase.type }
            if !list.isEmpty { games(phase.label, list) {} }
        }
    }

    private func games(_ title: String, _ list: [TeamGame], @ViewBuilder footer: () -> some View) -> some View {
        VStack(spacing: 10) {
            SectionTitle(title)
            VStack(spacing: 0) {
                ForEach(list) { game in
                    TeamGameRow(game: game)
                    if game.id != list.last?.id { Divider() }
                }
                footer()
            }
            .modifier(InsetCard())
        }
    }
}

/// One game of the team: the day, home or away, the opponent, the result.
struct TeamGameRow: View {
    let game: TeamGame
    @Environment(AppModel.self) private var model

    var body: some View {
        PaneLink(value: Route.game(game.id)) {
            HStack(spacing: 8) {
                Text(GameDay.shortLabel(game.day))
                    .font(.footnote)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(width: 50, alignment: .leading)
                Text(game.atHome ? "vs" : "@")
                    .font(.footnote)
                    .foregroundStyle(.tertiary)
                    .frame(width: 18, alignment: .leading)
                Logo(game.opp.team, size: 24)
                Text(game.opp.name).font(.subheadline.weight(.medium)).lineLimit(1)
                if game.cupTag != nil {
                    Image(systemName: "trophy.fill").font(.system(size: 9)).foregroundStyle(.secondary)
                        .accessibilityLabel(game.cupTag ?? "")
                } else if game.phase != 2 {
                    Text(game.phase == 3 ? "Playoffs" : "Play-in").font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 4)
                result.lineLimit(1).fixedSize()
            }
            .padding(.vertical, 9)
            .contentShape(.rect)
        }
        .buttonStyle(.flat)
    }

    @ViewBuilder private var result: some View {
        if model.spoils(game.id, date: game.date, state: game.state) {
            // No-spoiler mode: the result of a game of the last days is asked for on its page.
            Image(systemName: "eye.slash").font(.footnote).foregroundStyle(.tertiary)
        } else if game.state == .post {
            HStack(spacing: 6) {
                Text(extra).font(.caption2).foregroundStyle(.tertiary)
                Text("\(game.us.score)–\(game.opp.score)").font(.subheadline).monospacedDigit()
                    .foregroundStyle(game.result == "W" ? .primary : .secondary)
                Text(game.result)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 20, height: 20)
                    .background(game.result == "W" ? Color.green : Color.red.opacity(0.75), in: .rect(cornerRadius: 6))
            }
        } else if game.state == .live {
            Text("\(game.detail)  \(game.us.score)–\(game.opp.score)")
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(Theme.live)
        } else if let date = game.date {
            Text(date.formatted(date: .omitted, time: .shortened))
                .font(.subheadline)
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
    }

    /// "OT", "2OT": what the final line adds.
    private var extra: String {
        game.detail.hasPrefix("Final/") ? game.detail.replacingOccurrences(of: "Final/", with: "") : ""
    }
}
