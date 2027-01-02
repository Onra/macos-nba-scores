import NBAKit
import SwiftUI

/// A player of the NBA: who he is, his season, his career, what he has won and what he earns.
struct TVPlayerPage: View {
    let id: String
    @Environment(AppModel.self) private var model

    var body: some View {
        Group {
            if let card = model.players[id] {
                TVPage {
                    header(card)
                    if !card.injury.isEmpty { injury(card) }
                    highlights(card)
                    facts(card)
                    season(card)
                    honors(card)
                    career(card)
                    salary(card)
                }
            } else {
                TVLoading(failed: model.failedPlayers.contains(id)) { await model.fetchPlayer(id, force: true) }
            }
        }
        .task(id: id) { await model.fetchPlayer(id) }
    }

    private func header(_ card: PlayerCard) -> some View {
        let active = !card.retired && card.status != "Free Agent" && !card.teamID.isEmpty
        let item = SearchResult(kind: .player, target: id, name: card.name, subtitle: card.teamText, image: card.headshot)
        return TVHero(colors: [model.colors(team: card.teamID).band]) {
            HStack(alignment: .bottom, spacing: 50) {
                RemoteImage(card.headshot).frame(width: 380, height: 280)
                VStack(alignment: .leading, spacing: 14) {
                    Text(card.name).font(.title.weight(.bold)).lineLimit(2).minimumScaleFactor(0.7)
                    Text([card.jersey, card.position, active ? "" : card.teamText].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.headline).foregroundStyle(.secondary)
                    HStack(spacing: 20) {
                        if active {
                            NavigationLink(value: Route.team(card.teamID, 0)) {
                                HStack(spacing: 12) {
                                    Logo(url: model.teams[card.teamID]?.logo, size: 40, dark: true)
                                    Text(model.teams[card.teamID]?.shortName ?? card.teamText)
                                }
                            }
                        }
                        TVFavoriteButton(item: item)
                        TVCompareButton(sport: .nba, id: id, name: card.name)
                    }
                    .padding(.top, 10)
                }
                Spacer(minLength: 0)
            }
        }
        .focusSection()
    }

    private func injury(_ card: PlayerCard) -> some View {
        TVBlock {
            HStack(spacing: 20) {
                Image(systemName: "cross.case.fill").font(.title3).foregroundStyle(.red)
                VStack(alignment: .leading, spacing: 4) {
                    Text(card.injury).font(.headline)
                    if let back = card.injuryReturn {
                        Text(back.hasPrefix("Out") ? back : "Expected back \(back) (estimate)").font(.callout).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .tvMargins()
    }

    /// The four figures that say the most: this season's, or the career's for a retired player.
    @ViewBuilder private func highlights(_ card: PlayerCard) -> some View {
        let season = card.seasonLines.first
        let stats = season?.stats ?? card.careerTotal
        let trends = season == nil ? [:] : card.seasonTrends
        if let stats, !(stats["PTS"] ?? "").isEmpty {
            VStack(alignment: .leading, spacing: 16) {
                TVHeading(season == nil ? "Career averages" : "\(card.seasonTitle) · \(season?.label ?? "")")
                TVFigures(items: ["PTS", "REB", "AST", "STL", "BLK", "FG%", "3P%"].map { ($0, stats[$0] ?? "–", trends[$0] ?? 0) })
                    .tvMargins()
            }
        }
    }

    private func facts(_ card: PlayerCard) -> some View {
        let age = [card.age.map(String.init) ?? "", card.dob.isEmpty ? "" : "(\(card.dob))"].filter { !$0.isEmpty }.joined(separator: " ")
        let facts: [(label: String, value: String)] = [
            ("Age", age), ("Height", Format.height(card.height)), ("Weight", Format.weight(card.weight)),
            ("Born", card.birthplace), ("Draft", card.draft), ("NBA", card.experience),
        ].filter { !$0.1.isEmpty }
        return VStack(alignment: .leading, spacing: 20) {
            TVFacts(items: facts, columns: 3)
            // The college opens its page: where it is, and its NBA players.
            if !card.college.isEmpty {
                NavigationLink(value: Route.college(CollegeKey(id: card.collegeID ?? "", name: card.college))) {
                    Label(card.college, systemImage: "graduationcap.fill")
                }
            }
        }
        .tvMargins()
    }

    @ViewBuilder private func season(_ card: PlayerCard) -> some View {
        let lines = card.seasonLines
        if lines.count > 1 {
            TVTable(title: card.seasonTitle, lead: "Split", columns: PlayerCard.columns,
                    lines: lines.enumerated().map { index, line in
                        TVLine(id: "\(index)", title: line.label, values: PlayerCard.columns.map { line.stats[$0] ?? "" }, strong: [2])
                    })
                .tvMargins()
        }
    }

    /// Where he stands for this season's awards, then what he has won: a title opens the bracket of its
    /// season, an award its voting, when there is one.
    @ViewBuilder private func honors(_ card: PlayerCard) -> some View {
        if !card.titles.isEmpty || !card.awards.isEmpty || card.eligibility != nil {
            VStack(alignment: .leading, spacing: 16) {
                TVHeading(card.titles.isEmpty ? "Awards" : "Titles and awards")
                if let eligibility = card.eligibility {
                    TVBlock { EligibilityCard(eligibility: eligibility) }.tvMargins()
                }
                if !card.titles.isEmpty || !card.awards.isEmpty {
                    ScrollView(.horizontal) {
                        LazyHStack(alignment: .top, spacing: TVLayout.gap) {
                            ForEach(card.titles) { TVHonorCard(award: $0, title: true, me: id) }
                            ForEach(card.awards) { TVHonorCard(award: $0, title: false, me: id) }
                        }
                        .padding(.horizontal, TVLayout.side)
                        .padding(.vertical, 28)
                    }
                    .scrollClipDisabled()
                }
            }
            .focusSection()
        }
    }

    /// Each season opens the team's page for that season; the career closes the table.
    @ViewBuilder private func career(_ card: PlayerCard) -> some View {
        if !card.career.isEmpty {
            TVTable(title: "Career by season", lead: "Season", columns: PlayerCard.columns,
                    lines: card.career.enumerated().map { index, line in
                        TVLine(id: "\(index):\(line.id)", mark: .logo(model.teams[line.teamID]?.logo), title: line.label, subtitle: line.team,
                               values: PlayerCard.columns.map { line.stats[$0] ?? "" }, strong: [2],
                               route: line.teamID.isEmpty ? nil : .team(line.teamID, Season.endYear(line.label)))
                    },
                    foot: card.careerTotal.map { total in
                        TVLine(id: "total", title: "Career", values: PlayerCard.columns.map { total[$0] ?? "" }, strong: Set(0..<PlayerCard.columns.count))
                    })
                .tvMargins()
        }
    }

    @ViewBuilder private func salary(_ card: PlayerCard) -> some View {
        let rows = card.salaryRows
        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: 16) {
                TVHeading("Salary")
                if let earnings = card.earnings() {
                    TVBlock { EarningsCard(earnings: earnings) }.tvMargins()
                }
                TVTable(lead: "Season", columns: ["Salary"],
                        lines: rows.map { row in
                            TVLine(id: row.id, title: row.season, subtitle: [row.team, row.note].filter { !$0.isEmpty }.joined(separator: " · "),
                                   values: [row.amount], strong: row.current ? [0] : [])
                        },
                        columnWidth: 260)
                    .tvMargins()
            }
        }
    }
}

/// A title or an award, with its seasons: it opens the bracket or the voting of the last one that has a page.
struct TVHonorCard: View {
    let award: Award
    let title: Bool
    let me: String

    var body: some View {
        let route = award.seasons.compactMap(route).first
        Group {
            if let route {
                NavigationLink(value: route) { label }.buttonStyle(.card)
            } else {
                label.modifier(TVPane()).focusable()
            }
        }
    }

    private var label: some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: title ? "trophy.fill" : "medal.fill").font(.title3).foregroundStyle(title ? .yellow : .orange)
            Spacer(minLength: 0)
            Text(award.label).font(.callout.weight(.semibold)).lineLimit(2).multilineTextAlignment(.leading)
            Text(award.seasons.joined(separator: ", ")).font(.caption).foregroundStyle(.secondary).lineLimit(2).multilineTextAlignment(.leading)
        }
        .padding(24)
        .frame(width: 380, height: 230, alignment: .topLeading)
    }

    private func route(_ season: String) -> Route? {
        let year = Season.endYear(season)
        if title {
            let table: Table = award.name.contains("Cup") ? .cup : .playoffs
            return year >= table.firstSeason ? .bracket(TableKey(table: table, season: year)) : nil
        }
        guard let kind = AwardKind(awardName: award.name), year >= kind.firstSeason else { return nil }
        return .award(AwardKey(kind: kind, season: year, me: me))
    }
}

/// Keeps a team or a player as a favourite, or lets it go.
struct TVFavoriteButton: View {
    let item: SearchResult
    @Environment(AppModel.self) private var model

    var body: some View {
        let kept = item.kind == .team ? model.isFavorite(team: item.target) : model.isFavorite(player: item.target)
        Button { model.toggleFavorite(item) } label: {
            Label(kept ? "Favourite" : "Add to favourites", systemImage: kept ? "star.fill" : "star")
        }
    }
}

/// From a player's page, the way to set him beside another of his sport.
struct TVCompareButton: View {
    let sport: Sport
    let id: String
    let name: String
    @State private var picking = false
    @State private var other: SearchResult?

    var body: some View {
        Button { picking = true } label: {
            Label("Compare", systemImage: "person.line.dotted.person.fill")
        }
        .fullScreenCover(isPresented: $picking) {
            TVComparePicker(sport: sport, me: id, name: name) { other = $0 }
        }
        .navigationDestination(item: $other) { picked in
            TVRouteView(route: .compare(CompareKey(sport: sport, a: id, b: picked.target)), sport: sport)
        }
    }
}
