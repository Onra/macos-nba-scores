import NBAKit
import SwiftUI

/// A coach's page: who he is, his record, his titles and awards, and his career season by season.
struct CoachView: View {
    let code: String
    @Environment(AppModel.self) private var model

    static let columns = ["W-L", "PCT", "FINISH", "PLAYOFFS"]
    static let widths: [CGFloat] = [52, 46, 52, 66]

    var body: some View {
        let coach = model.coaches[code]
        ScrollView {
            if let coach {
                VStack(spacing: 18) {
                    header(coach)
                    facts(coach)
                    honors(coach)
                    career(coach)
                }
                .padding(.horizontal, Theme.margin)
                .padding(.bottom, 24)
            } else {
                LoadingView(failed: model.failedCoaches.contains(code)) { await model.fetchCoach(code, force: true) }
            }
        }
        .background(Theme.page)
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await model.fetchCoach(code, force: true) }
        .task(id: code) { await model.fetchCoach(code) }
    }

    /// The band is in the colour of the team he coaches today, when he coaches one.
    private func header(_ coach: CoachPage) -> some View {
        let current = coach.seasons.first.flatMap { $0.year >= model.seasonYear ? $0.teamID : nil } ?? ""
        return Band(colors: current.isEmpty ? .neutral : model.colors(team: current)) {
            HStack(alignment: .center, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(coach.name).font(.title2.weight(.bold)).lineLimit(2).minimumScaleFactor(0.8)
                    Text(coach.role).font(.subheadline.weight(.medium)).opacity(0.85)
                    if !coach.recordText.isEmpty {
                        Text(coach.recordText).font(.title3.weight(.bold)).monospacedDigit().padding(.top, 2)
                    }
                }
                Spacer(minLength: 4)
                ZStack {
                    if coach.photo == nil {
                        Image(systemName: "person.fill").font(.system(size: 40)).opacity(0.4)
                    }
                    RemoteImage(coach.photo, fill: true)
                }
                .frame(width: 84, height: 110)
                .background(.white.opacity(0.14))
                .clipShape(.rect(cornerRadius: 14))
            }
            .padding(18)
        }
    }

    private func facts(_ coach: CoachPage) -> some View {
        func day(_ date: Date?) -> String { date.map { $0.formatted(.dateTime.day().month().year()) } ?? "" }
        var facts: [(String, String)] = []
        if coach.died.isEmpty {
            facts.append(("Age", [coach.age().map(String.init) ?? "", coach.born.isEmpty ? "" : "(\(day(coach.birthDate)))"]
                .filter { !$0.isEmpty }.joined(separator: " ")))
        } else {
            facts.append(("Born", day(coach.birthDate)))
            facts.append(("Died", [day(coach.deathDate), coach.age().map { "(aged \($0))" } ?? ""].filter { !$0.isEmpty }.joined(separator: " ")))
        }
        facts += [("From", coach.birthplace), ("Playoffs", coach.playoffsText), ("Hall of Fame", coach.hallOfFame)]
        let shown = facts.filter { !$0.1.isEmpty }
        return VStack(spacing: 0) {
            ForEach(Array(shown.enumerated()), id: \.offset) { _, fact in
                FactRow(label: fact.0, value: fact.1)
                Divider()
            }
            if !coach.college.isEmpty {
                LinkRow(label: "College", value: coach.college, route: .college(CollegeKey(id: "", name: coach.college)))
                Divider()
            }
            // His card as a player, found on ESPN by his name.
            if !coach.asPlayer.isEmpty {
                LinkRow(label: "As player", value: coach.asPlayer, route: .playerNamed(coach.name, nil))
                Divider()
            }
        }
        .padding(.bottom, -1)
        .clipped()
        .modifier(InsetCard())
    }

    /// A title opens the bracket of its season, an award its voting with his line marked.
    @ViewBuilder private func honors(_ coach: CoachPage) -> some View {
        if !coach.titles.isEmpty || !coach.coachOfTheYear.isEmpty {
            VStack(spacing: 10) {
                SectionTitle(coach.titles.isEmpty ? "Awards" : "Titles and awards")
                VStack(spacing: 0) {
                    if !coach.titles.isEmpty {
                        HonorRow(label: label("NBA Champion", coach.titles), seasons: coach.titles, title: true) { season in
                            let year = Season.endYear(season)
                            return year >= Table.playoffs.firstSeason ? .bracket(TableKey(table: .playoffs, season: year)) : nil
                        }
                    }
                    if !coach.titles.isEmpty, !coach.coachOfTheYear.isEmpty { Divider() }
                    if !coach.coachOfTheYear.isEmpty {
                        HonorRow(label: label("Coach of the Year", coach.coachOfTheYear), seasons: coach.coachOfTheYear, title: false) { season in
                            let year = Season.endYear(season)
                            return year >= AwardKind.coy.firstSeason ? .award(AwardKey(kind: .coy, season: year, me: code)) : nil
                        }
                    }
                }
                .modifier(InsetCard())
            }
        }
    }

    private func label(_ name: String, _ seasons: [String]) -> String {
        seasons.count > 1 ? "\(seasons.count)× \(name)" : name
    }

    /// Each season opens the team's page for that season.
    @ViewBuilder private func career(_ coach: CoachPage) -> some View {
        if !coach.seasons.isEmpty {
            let rows: [StatRow<CoachSeason>] = [.header("Season")] + coach.seasons.enumerated().map { index, season in
                StatRow(id: "\(index):\(season.id)", item: season,
                        cells: season.assistant ? [] : [StatCell(season.record, bold: true), StatCell(season.pct),
                                                        StatCell(season.finishText), StatCell(season.playoffs)],
                        route: season.teamID.isEmpty ? nil : .team(season.teamID, season.year))
            }
            VStack(spacing: 10) {
                SectionTitle("Career by season")
                StatTable(columns: CoachView.columns, widths: CoachView.widths, leadWidth: 136, rows: rows) { season in
                    HStack(spacing: 5) {
                        Text(season.season).font(.subheadline.weight(season.champion ? .bold : .regular)).monospacedDigit()
                        Text(season.team).font(.caption2.weight(.medium)).foregroundStyle(.secondary)
                        if season.champion {
                            Image(systemName: "trophy.fill").font(.system(size: 9)).foregroundStyle(.yellow)
                        } else if season.assistant {
                            Text("Asst.").font(.caption2).foregroundStyle(.tertiary)
                        }
                    }
                    .opacity(season.assistant ? 0.7 : 1)
                }
                .padding(.vertical, 6)
                .background(Theme.card, in: .rect(cornerRadius: Theme.cardRadius))
                .clipShape(.rect(cornerRadius: Theme.cardRadius))
            }
        }
    }
}

/// Today's head coach of a team: what the search knows of a coach is his team.
struct TeamCoachView: View {
    let team: String
    @Environment(AppModel.self) private var model
    @State private var code: String?
    @State private var failed = false

    var body: some View {
        if let code {
            CoachView(code: code)
        } else {
            ScrollView {
                LoadingView(failed: failed) { await find() }
            }
            .background(Theme.page)
            .task { await find() }
        }
    }

    private func find() async {
        failed = false
        code = await model.coachCode(team: team)
        failed = code == nil
    }
}

/// A player known by his name only: his card once ESPN's search has found him, else a way out.
struct PlayerLookupView: View {
    let name: String
    /// His page elsewhere, when ESPN does not have him.
    let elsewhere: URL?
    @Environment(AppModel.self) private var model
    @State private var id: String?
    @State private var missing = false

    var body: some View {
        if let id {
            PlayerView(id: id)
        } else {
            ScrollView {
                if missing {
                    ContentUnavailableView {
                        Label(name, systemImage: "person.fill.questionmark")
                    } description: {
                        Text("ESPN has no card for him.")
                    } actions: {
                        if let elsewhere {
                            Button("See him on Basketball-Reference") { model.web = WebPage(url: elsewhere) }.buttonStyle(.glass)
                        }
                    }
                    .padding(.top, 40)
                } else {
                    LoadingView()
                }
            }
            .background(Theme.page)
            .task {
                id = await model.athlete(named: name)
                missing = id == nil
            }
        }
    }
}
