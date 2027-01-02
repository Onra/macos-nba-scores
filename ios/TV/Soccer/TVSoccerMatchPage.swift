import LeagueKit
import NBAKit
import SoccerKit
import SwiftUI

/// A match of the Champions League: the two clubs face to face, the home one first as football writes
/// it, then what happened in it, the figures of both, their line-ups and what is written about it.
struct TVSoccerMatchPage: View {
    let id: String
    @Environment(AppModel.self) private var model
    @Environment(SoccerModel.self) private var ucl
    @Environment(FrenchTVStore.self) private var tv
    @Environment(\.scenePhase) private var phase
    /// The team whose line-up shows: 0 home, 1 away.
    @State private var shown = 0

    var body: some View {
        let detail = ucl.details[id]
        let match = detail?.match ?? ucl.match(id)
        // In no-spoiler mode the page says who plays and no more, until the result is asked for.
        let hidden = match.map { model.spoils(id, date: $0.date, state: $0.game.state) } ?? model.noSpoilers
        Group {
            if let match {
                TVPage {
                    hero(match, hidden: hidden)
                    if hidden {
                        TVSpoilerCover { model.reveal(id) }
                    } else if let detail {
                        parts(detail)
                    } else {
                        TVLoading(failed: ucl.failedDetails.contains(id)) { await ucl.fetchDetail(id, force: true) }
                    }
                }
            } else {
                TVLoading(failed: ucl.failedDetails.contains(id)) { await ucl.fetchDetail(id, force: true) }
            }
        }
        .task(id: detail?.match.state) { await ucl.fetchArticles(match: id) }
        // While the match is on screen: every 30 s when it is played, every 5 minutes before kick-off.
        .task(id: phase) {
            guard phase == .active else { return }
            while !Task.isCancelled {
                await ucl.fetchDetail(id)
                guard let state = ucl.details[id]?.match.state, state != "post" else { return }
                try? await Task.sleep(for: .seconds(state == "in" ? 30 : 300))
            }
        }
    }

    // MARK: The top

    private func hero(_ match: Match, hidden: Bool) -> some View {
        let game = match.game
        var facts = [[match.venue, match.city].filter { !$0.isEmpty }.joined(separator: ", ")]
        if let channel = tv.channels(for: game, sport: .ucl).first { facts.append("🇫🇷 \(channel)") }
        if !hidden { facts += decided(match) }
        let other = otherLeg(match)
        let home = match.home.team, away = match.away.team
        return TVMatchHero(away: game.home, home: game.away, state: game.state, status: status(match),
                           facts: facts.filter { !$0.isEmpty }, note: match.stage, hidden: hidden,
                           awayRoute: home.id.isEmpty ? nil : .ucl(.team(home.id)),
                           homeRoute: away.id.isEmpty ? nil : .ucl(.team(away.id)),
                           colors: [TVSoccer.colors(home, ucl).band, TVSoccer.colors(away, ucl).band]) {
            if match.over, !hidden {
                TVAction(title: "Highlights", symbol: "play.fill", busy: ucl.openingRecap == id) {
                    Task { await ucl.openRecap(id) }
                }
            }
            if let other {
                NavigationLink(value: Route.ucl(.match(other.id))) {
                    Label(other.leg == 2 ? "2nd leg" : "1st leg", systemImage: "arrow.left.arrow.right")
                }
            }
        }
        .task(id: id) { await tv.load(for: game) }
    }

    /// The kick-off before the match, then its minute, "HT" or "FT".
    private func status(_ match: Match) -> String {
        guard match.state == "pre", let date = match.date else { return match.detail }
        let day = date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
        return match.timeValid ? date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute()) : "\(day) · TBD"
    }

    /// What the score alone does not say: the shootout, and how the tie stands over its two legs.
    private func decided(_ match: Match) -> [String] {
        var lines: [String] = []
        if match.onPenalties, let home = match.home.shootout, let away = match.away.shootout {
            lines.append("\(home)–\(away) on penalties")
        }
        if !match.outcome.isEmpty {
            lines.append(match.outcome)
        } else if match.state != "pre", let home = match.home.aggregate, let away = match.away.aggregate {
            lines.append("\(home)–\(away) on aggregate")
        }
        return lines
    }

    /// The other match of a tie of two legs, among the matches the seasons on hand list.
    private func otherLeg(_ match: Match) -> Match? {
        guard match.round.knockout, match.leg != nil else { return nil }
        let clubs = Set([match.home.team.id, match.away.team.id])
        for season in ucl.seasons.values {
            guard season.contains(where: { $0.id == match.id }) else { continue }
            return season.first { $0.id != match.id && $0.round == match.round && Set([$0.home.team.id, $0.away.team.id]) == clubs }
        }
        return nil
    }

    // MARK: The parts

    @ViewBuilder private func parts(_ detail: MatchDetail) -> some View {
        let match = detail.match
        let played = match.state != "pre"
        if played {
            if detail.events.isEmpty {
                TVSoccerNote(text: "Nothing to tell yet", symbol: "sportscourt")
            } else {
                VStack(alignment: .leading, spacing: 20) {
                    TVHeading("Timeline")
                    TVSoccerTimeline(events: detail.events, home: match.home.team, away: match.away.team).tvMargins()
                }
            }
        }
        if let articles = ucl.articles[id], !articles.isEmpty {
            TVShelf("Read") { ForEach(articles) { TVArticleCard(article: $0) } }
        }
        if played, !detail.stats.isEmpty { stats(detail) }
        lineups(detail)
        facts(detail)
    }

    /// The figures of both clubs, each as two bars that grow from the middle.
    private func stats(_ detail: MatchDetail) -> some View {
        let home = TVSoccer.colors(detail.match.home.team, ucl), away = TVSoccer.colors(detail.match.away.team, ucl)
        let tints = CompareView.tints(home, away, dark: true)
        let lit = CompareView.tints(home, away, dark: false)
        return VStack(alignment: .leading, spacing: 20) {
            TVHeading("Team stats")
            VStack(spacing: 2) {
                HStack(spacing: 16) {
                    Logo(url: detail.match.home.team.logo, size: 46)
                    Text(TVSoccer.name(detail.match.home.team))
                    Spacer()
                    Text(TVSoccer.name(detail.match.away.team))
                    Logo(url: detail.match.away.team.logo, size: 46)
                }
                .font(.headline)
                .padding(.horizontal, 24)
                .padding(.bottom, 10)
                ForEach(detail.stats) { stat in
                    TVSoccerStatRow(stat: stat, tints: tints, lit: lit)
                }
            }
            .padding(.vertical, 20)
            .padding(.horizontal, 8)
            .modifier(TVPane())
            .focusSection()
            .tvMargins()
        }
    }

    /// The sheet of one club, picked above it: its eleven, then its substitutes. A line opens the player.
    @ViewBuilder private func lineups(_ detail: MatchDetail) -> some View {
        if detail.lineups.count == 2 {
            let lineup = detail.lineups[min(shown, 1)]
            VStack(alignment: .leading, spacing: 20) {
                TVHeading(title: "Line-ups") {
                    Picker("Team", selection: $shown) {
                        ForEach(0..<2, id: \.self) { Text(TVSoccer.name(detail.lineups[$0].team)).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 700)
                }
                sheet(lineup.formation.isEmpty ? "Starting eleven" : "Starting eleven · \(lineup.formation)", lineup.starters)
                if !lineup.bench.isEmpty { sheet("Substitutes", lineup.bench) }
            }
        } else {
            TVSoccerNote(text: "The line-ups come out about an hour before kick-off")
        }
    }

    private func sheet(_ title: String, _ players: [LineupPlayer]) -> some View {
        TVTable(title: title, lead: "Player", columns: ["Goals", "Cards", "On", "Off", "Pos"],
                lines: players.enumerated().map { index, player in
                    TVLine(id: player.id.isEmpty ? "place-\(index)" : player.id, rank: player.jersey, title: player.name,
                           values: [player.goals > 0 ? "\(player.goals)" : "", (player.yellow ? "🟨" : "") + (player.red ? "🟥" : ""),
                                    player.on, player.off, player.pos.split(separator: "-").first.map(String.init) ?? player.pos],
                           strong: [0], route: player.id.isEmpty ? nil : .ucl(.player(player.id)))
                },
                columnWidth: 130)
            .tvMargins()
    }

    @ViewBuilder private func facts(_ detail: MatchDetail) -> some View {
        let match = detail.match
        let lines: [(label: String, value: String)] = [
            ("Stadium", [match.venue, match.city].filter { !$0.isEmpty }.joined(separator: ", ")),
            ("Attendance", detail.attendance.map { $0.formatted(.number.locale(Locale(identifier: "en_US"))) } ?? ""),
            ("Referee", detail.referee),
            ("Round", match.stage),
        ].filter { !$0.1.isEmpty }
        if !lines.isEmpty {
            TVFacts(items: lines, columns: min(lines.count, 4)).tvMargins()
        }
    }
}

/// What happened in a match, minute by minute: the home club's on the left, the away club's on the
/// right. A line opens the player it is about.
struct TVSoccerTimeline: View {
    let events: [MatchEvent]
    let home: TeamRef
    let away: TeamRef

    private static let minuteWidth: CGFloat = 130

    var body: some View {
        VStack(spacing: 2) {
            HStack(spacing: 24) {
                HStack(spacing: 16) {
                    Text(TVSoccer.name(home))
                    Logo(url: home.logo, size: 46)
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
                Color.clear.frame(width: TVSoccerTimeline.minuteWidth, height: 1)
                HStack(spacing: 16) {
                    Logo(url: away.logo, size: 46)
                    Text(TVSoccer.name(away))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .font(.headline)
            .padding(.horizontal, 24)
            .padding(.bottom, 10)
            ForEach(events) { event in
                if event.playerID.isEmpty {
                    TVStillRow { row(event) }
                } else {
                    NavigationLink(value: Route.ucl(.player(event.playerID))) { row(event) }.buttonStyle(TVRowStyle())
                }
            }
        }
        .padding(.vertical, 20)
        .padding(.horizontal, 8)
        .modifier(TVPane())
        .focusSection()
    }

    private func row(_ event: MatchEvent) -> some View {
        HStack(spacing: 24) {
            side(event.home ? event : nil, leading: false)
            Text(event.minute).font(.callout.weight(.semibold)).monospacedDigit().foregroundStyle(.secondary)
                .frame(width: TVSoccerTimeline.minuteWidth)
            side(event.home ? nil : event, leading: true)
        }
    }

    @ViewBuilder private func side(_ event: MatchEvent?, leading: Bool) -> some View {
        if let event {
            HStack(spacing: 16) {
                if leading { mark(event).frame(width: 36) }
                VStack(alignment: leading ? .leading : .trailing, spacing: 0) {
                    Text(event.player).font(.body.weight(event.isGoal ? .bold : .medium)).lineLimit(1)
                    let more = detail(event)
                    if !more.isEmpty { Text(more).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                }
                if !leading { mark(event).frame(width: 36) }
            }
            .frame(maxWidth: .infinity, alignment: leading ? .leading : .trailing)
        } else {
            Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
        }
    }

    private func detail(_ event: MatchEvent) -> String {
        switch event.kind {
        case .goal: event.other.isEmpty ? "" : "Assist: \(event.other)"
        case .penalty: "Penalty"
        case .ownGoal: "Own goal"
        case .missedPenalty: "Penalty missed"
        case .substitution: event.other.isEmpty ? "" : "for \(event.other)"
        case .secondYellow: "Second yellow card"
        case .yellow: "Yellow card"
        case .red: "Red card"
        }
    }

    @ViewBuilder private func mark(_ event: MatchEvent) -> some View {
        switch event.kind {
        case .goal, .penalty: Image(systemName: "soccerball").font(.headline)
        case .ownGoal: Image(systemName: "soccerball").font(.headline).foregroundStyle(.red)
        case .missedPenalty: Image(systemName: "xmark.circle").font(.headline).foregroundStyle(.secondary)
        case .yellow: TVSoccerCard(color: .yellow)
        case .secondYellow, .red: TVSoccerCard(color: .red)
        case .substitution: Image(systemName: "arrow.left.arrow.right").font(.callout.weight(.semibold)).foregroundStyle(.green)
        }
    }
}

/// A card shown to a player.
struct TVSoccerCard: View {
    let color: Color

    var body: some View {
        RoundedRectangle(cornerRadius: 4).fill(color).frame(width: 20, height: 28)
    }
}

/// A figure of a match for both clubs: the home club's on the left, the away club's on the right, and
/// between them two bars that say who had more of it. The remote stops on it.
struct TVSoccerStatRow: View {
    let stat: MatchStat
    /// The colours of the bars on the page, and under the remote, where the line is white.
    let tints: (left: Color, right: Color)
    let lit: (left: Color, right: Color)
    @FocusState private var focused: Bool

    var body: some View {
        TVRowBack(lit: focused) {
            HStack(spacing: 24) {
                Text(stat.home).font(.body.weight(.bold)).monospacedDigit().frame(width: 120, alignment: .trailing)
                bar(stat.share, color: focused ? lit.left : tints.left, alignment: .trailing)
                Text(stat.label).font(.callout).lineLimit(1).minimumScaleFactor(0.7).frame(width: 300)
                bar(1 - stat.share, color: focused ? lit.right : tints.right, alignment: .leading)
                Text(stat.away).font(.body.weight(.bold)).monospacedDigit().frame(width: 120, alignment: .leading)
            }
        }
        .focusable()
        .focused($focused)
    }

    private func bar(_ share: Double, color: Color, alignment: Alignment) -> some View {
        GeometryReader { proxy in
            Capsule().fill(color)
                .frame(width: max(12, proxy.size.width * min(max(share, 0), 1)))
                .frame(maxWidth: .infinity, alignment: alignment)
        }
        .frame(height: 12)
        .background(Color.gray.opacity(0.25), in: .capsule)
    }
}
