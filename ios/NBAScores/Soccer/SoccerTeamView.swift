import LeagueKit
import NBAKit
import SoccerKit
import SwiftUI

/// A club in the Champions League: where it stands in the league phase, its matches of the season
/// (those to come, then those played, the latest first) and its players.
struct SoccerTeamView: View {
    let id: String
    @Environment(AppModel.self) private var model
    @Environment(SoccerModel.self) private var ucl
    @State private var showing = Part.matches

    enum Part: String, CaseIterable {
        case matches = "Matches"
        case squad = "Squad"
    }

    var body: some View {
        let squad = ucl.squads[id]
        let team = squad?.team ?? ucl.teams[id]
        ScrollView {
            LazyVStack(spacing: 14) {
                if let squad {
                    header(squad)
                    Picker("Part", selection: $showing) {
                        ForEach(Part.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                .labelsHidden()
                    switch showing {
                    case .matches: matches
                    case .squad: players(squad)
                    }
                } else {
                    LoadingView(failed: ucl.failedSquads.contains(id)) { await ucl.fetchSquad(id, force: true) }
                }
            }
            .padding(.horizontal, Theme.margin)
            .padding(.bottom, 24)
        }
        .background(Theme.page)
        .navigationTitle(team?.shortName ?? team?.name ?? "Club")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if let team {
                    FavoriteButton(item: SearchResult(kind: .team, target: id, name: team.name, image: team.logo))
                }
            }
        }
        .refreshable {
            await ucl.fetchSquad(id, force: true)
            await ucl.fetchSeason(ucl.season, force: true)
        }
        .task(id: id) {
            await ucl.fetchSquad(id)
            await ucl.fetchSeason(ucl.season)
        }
    }

    private func header(_ squad: Squad) -> some View {
        let line = ucl.tables[ucl.season]?.first { $0.team.id == id }
        return Band(colors: TeamColors(squad.team) ?? ucl.colors(team: id)) {
            HStack(spacing: 16) {
                RemoteImage(squad.team.logo, dark: true).frame(width: 76, height: 76)
                VStack(alignment: .leading, spacing: 4) {
                    Text(squad.team.name).font(.title2.weight(.bold)).lineLimit(2).minimumScaleFactor(0.7)
                    if let line {
                        Text("\(NHLTeamView.ordinal(line.rank)) in the league phase · \(line.points) pts")
                            .font(.footnote.weight(.medium))
                            .monospacedDigit()
                            .opacity(0.88)
                    } else if ucl.season > 0 {
                        Text("Not in the \(SoccerModel.label(ucl.season)) league phase").font(.footnote.weight(.medium)).opacity(0.88)
                    }
                    if !squad.coach.isEmpty {
                        Text("Coach · \(squad.coach)").font(.footnote).opacity(0.88)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(18)
        }
    }

    // MARK: Matches

    @ViewBuilder private var matches: some View {
        if let season = ucl.seasons[ucl.season] {
            let own = season.filter { $0.home.team.id == id || $0.away.team.id == id }
            let upcoming = own.filter { !$0.over }
            let played = Array(own.filter(\.over).reversed())
            if !upcoming.isEmpty { list("Next matches", upcoming) }
            if !played.isEmpty { list("Results", played) }
            if own.isEmpty {
                Text("No match in the Champions League this season").font(.subheadline).foregroundStyle(.secondary).padding(.top, 28)
            }
        } else {
            LoadingView(failed: ucl.failedSeasons.contains(ucl.season)) { await ucl.fetchSeason(ucl.season, force: true) }
        }
    }

    private func list(_ title: String, _ matches: [Match]) -> some View {
        VStack(spacing: 10) {
            SectionTitle(title)
            VStack(spacing: 0) {
                ForEach(matches) { match in
                    row(match)
                    if match.id != matches.last?.id { Divider() }
                }
            }
            .modifier(InsetCard())
        }
    }

    private func row(_ match: Match) -> some View {
        let atHome = match.home.team.id == id
        let opp = atHome ? match.away.team : match.home.team
        return PaneLink(value: Route.ucl(.match(match.id))) {
            HStack(spacing: 8) {
                Text(atHome ? "vs" : "@").font(.footnote).foregroundStyle(.tertiary).frame(width: 18, alignment: .leading)
                Logo(url: opp.logo, size: 24)
                VStack(alignment: .leading, spacing: 1) {
                    Text(opp.shortName ?? opp.name).font(.subheadline.weight(.medium)).lineLimit(1)
                    if match.round.knockout {
                        Text(match.stage).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                Spacer(minLength: 4)
                result(match, atHome: atHome).lineLimit(1).fixedSize()
            }
            .padding(.vertical, 9)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private func result(_ match: Match, atHome: Bool) -> some View {
        let us = atHome ? match.home : match.away
        let them = atHome ? match.away : match.home
        let score = "\(us.score ?? 0)–\(them.score ?? 0)"
        if model.spoils(match.game) {
            Image(systemName: "eye.slash").font(.footnote).foregroundStyle(.tertiary)
        } else if match.over {
            let letter = match.result(for: id)
            HStack(spacing: 6) {
                if let date = match.date {
                    Text(NFLDates.short.string(from: date)).font(.caption).monospacedDigit().foregroundStyle(.tertiary)
                }
                Text(match.onPenalties ? "\(score) (\(us.shootout ?? 0)–\(them.shootout ?? 0) p)" : score)
                    .font(.subheadline).monospacedDigit()
                    .foregroundStyle(letter == "L" ? .secondary : .primary)
                Text(letter)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 20, height: 20)
                    .background(letter == "W" ? Color.green : letter == "D" ? Color.gray : Color.red.opacity(0.75), in: .rect(cornerRadius: 6))
            }
        } else if match.live {
            Text("\(match.detail)  \(score)").font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(Theme.live)
        } else if let date = match.date {
            VStack(alignment: .trailing, spacing: 1) {
                Text(NFLDates.brief.string(from: date)).font(.subheadline).monospacedDigit()
                Text(match.timeValid ? date.formatted(date: .omitted, time: .shortened) : "TBD").font(.caption).monospacedDigit()
            }
            .foregroundStyle(.secondary)
        }
    }

    // MARK: Squad

    @ViewBuilder private func players(_ squad: Squad) -> some View {
        if squad.lines.isEmpty {
            Text("No squad yet").font(.subheadline).foregroundStyle(.secondary).padding(.top, 28)
        } else {
            ForEach(squad.lines) { line in
                VStack(spacing: 10) {
                    SectionTitle(line.title)
                    VStack(spacing: 0) {
                        ForEach(line.players) { player in
                            PaneLink(value: Route.ucl(.player(player.id))) {
                                HStack(spacing: 10) {
                                    Text(player.jersey).font(.footnote.weight(.semibold)).monospacedDigit().foregroundStyle(.secondary)
                                        .frame(width: 24, alignment: .trailing)
                                    Text(player.name).font(.subheadline.weight(.medium)).lineLimit(1)
                                    Spacer(minLength: 4)
                                    if let age = player.age {
                                        Text("\(age)").font(.caption).monospacedDigit().foregroundStyle(.tertiary)
                                    }
                                    Text(player.country).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                    RemoteImage(player.flag).frame(width: 20, height: 20)
                                }
                                .padding(.vertical, 9)
                                .contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                            if player.id != line.players.last?.id { Divider() }
                        }
                    }
                    .modifier(InsetCard())
                }
            }
        }
    }
}
