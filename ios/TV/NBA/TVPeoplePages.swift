import NBAKit
import SwiftUI

/// A head coach: who he is, his record, and his seasons on a bench.
struct TVCoachPage: View {
    let code: String
    @Environment(AppModel.self) private var model

    var body: some View {
        Group {
            if let coach = model.coaches[code] {
                TVPage {
                    TVHero(colors: [model.colors(team: coach.lastHeadSeason?.teamID ?? "").band]) {
                        HStack(alignment: .bottom, spacing: 50) {
                            RemoteImage(coach.photo, fill: true).frame(width: 240, height: 300).clipShape(.rect(cornerRadius: 20))
                            VStack(alignment: .leading, spacing: 12) {
                                Text(coach.name).font(.title.weight(.bold))
                                Text(coach.role).font(.headline).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                        }
                    }
                    TVFigures(items: [("Record", coach.recordText, 0), ("Playoffs", coach.playoffsText.isEmpty ? "–" : coach.playoffsText, 0),
                                      ("Titles", "\(coach.titles.count)", 0), ("Coach of the Year", "\(coach.coachOfTheYear.count)", 0)])
                        .tvMargins()
                    TVFacts(items: [
                        ("Age", coach.age().map(String.init) ?? ""), ("Born", [coach.born, coach.birthplace].filter { !$0.isEmpty }.joined(separator: " · ")),
                        ("Died", coach.died), ("College", coach.college), ("High school", coach.highSchool), ("Hall of Fame", coach.hallOfFame),
                        ("Titles", coach.titles.joined(separator: ", ")), ("Coach of the Year", coach.coachOfTheYear.joined(separator: ", ")),
                    ].filter { !$0.1.isEmpty }, columns: 3)
                        .tvMargins()
                    TVTable(title: "Season by season", lead: "Season", columns: ["W-L", "PCT", "Finish", "Playoffs"],
                            lines: coach.seasons.map { season in
                                TVLine(id: season.id, mark: .logo(model.teams[season.teamID]?.logo), title: season.season,
                                       subtitle: [season.team, season.assistant ? "assistant" : "", season.champion ? "champions" : ""].filter { !$0.isEmpty }.joined(separator: " · "),
                                       values: season.assistant ? [] : [season.record, season.pct, season.finishText, season.playoffs],
                                       strong: season.champion ? [3] : [], dim: season.assistant,
                                       route: season.teamID.isEmpty ? nil : .team(season.teamID, season.year))
                            },
                            columnWidth: 200)
                        .tvMargins()
                }
            } else {
                TVLoading(failed: model.failedCoaches.contains(code)) { await model.fetchCoach(code, force: true) }
            }
        }
        .task(id: code) { await model.fetchCoach(code) }
    }
}

/// Today's head coach of a team, which is all the search knows of a coach.
struct TVTeamCoachPage: View {
    let team: String
    @Environment(AppModel.self) private var model
    @State private var code: String?
    @State private var missing = false

    var body: some View {
        Group {
            if let code {
                TVCoachPage(code: code)
            } else if missing {
                ContentUnavailableView("No coach found", systemImage: "person.fill.questionmark")
            } else {
                TVLoading()
            }
        }
        .task(id: team) {
            code = await model.coachCode(team: team)
            missing = code == nil
        }
    }
}

/// A player known by his name only: a college's players. His page when ESPN has him.
struct TVPlayerLookupPage: View {
    let name: String
    @Environment(AppModel.self) private var model
    @State private var id: String?
    @State private var missing = false

    var body: some View {
        Group {
            if let id {
                TVPlayerPage(id: id)
            } else if missing {
                ContentUnavailableView("\(name) has no page here", systemImage: "person.fill.questionmark",
                                       description: Text("ESPN has no page for players of that time."))
            } else {
                TVLoading()
            }
        }
        .task(id: name) {
            id = await model.athlete(named: name)
            missing = id == nil
        }
    }
}

/// A college: where it is, what its team has won, and the players it sent to the NBA.
struct TVCollegePage: View {
    let key: CollegeKey
    @Environment(AppModel.self) private var model

    var body: some View {
        Group {
            if let college = model.colleges[key] {
                TVPage {
                    TVHero(colors: [RGB(hex: college.color)?.color ?? .gray]) {
                        HStack(spacing: 50) {
                            RemoteImage(college.logo, dark: true).frame(width: 220, height: 220)
                            VStack(alignment: .leading, spacing: 10) {
                                Text(college.title).font(.title2.weight(.bold)).lineLimit(2)
                                Text([college.team, college.location.isEmpty ? college.city : college.location].filter { !$0.isEmpty }.joined(separator: " · "))
                                    .font(.headline).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                        }
                    }
                    TVFacts(items: [
                        ("Conference", college.conference), ("Arena", college.arena), ("Coach", college.coach), ("Founded", college.founded),
                        ("Students", college.students), ("Kind", college.kind), ("All-time record", college.allTime),
                        ("National titles", college.championships.joined(separator: ", ")),
                        ("Final Fours", college.finalFours > 0 ? "\(college.finalFours)" : ""),
                    ].filter { !$0.1.isEmpty }, columns: 3)
                        .tvMargins()
                    if !college.summary.isEmpty {
                        TVBlock { Text(college.summary).font(.body).lineSpacing(6) }.tvMargins()
                    }
                    if !college.alumni.isEmpty {
                        TVTable(title: college.alumniCount > college.alumni.count ? "NBA players · the first \(college.alumni.count) of \(college.alumniCount)" : "NBA players",
                                lead: "Player", columns: ["Years", "G", "PPG", "RPG", "APG"],
                                lines: college.alumni.map { player in
                                    TVLine(id: player.id, title: player.name,
                                           subtitle: [player.active ? "active" : "", player.hallOfFame ? "Hall of Fame" : ""].filter { !$0.isEmpty }.joined(separator: " · "),
                                           values: [player.years, "\(player.games)", player.ppg, player.rpg, player.apg], strong: [2],
                                           route: .playerNamed(player.name, player.page))
                                },
                                columnWidth: 150)
                            .tvMargins()
                    }
                }
            } else {
                TVLoading(failed: model.failedColleges.contains(key)) { await model.fetchCollege(key, force: true) }
            }
        }
        .task(id: key) { await model.fetchCollege(key) }
    }
}

/// What stood out in the games of a night: who scored the most, the triple-doubles, the close games.
struct TVNightPage: View {
    let day: String
    @Environment(AppModel.self) private var model
    @State private var revealed = false

    var body: some View {
        let recap = model.night(day)
        TVPage {
            TVHeading("The night in brief", subtitle: GameDay.label(day))
            if model.noSpoilers, !revealed {
                TVSpoilerCover { revealed = true }
            } else if let recap {
                if !recap.scorers.isEmpty {
                    TVShelf("Top scorers") { ForEach(recap.scorers) { card($0, figure: "\($0.points)", unit: "PTS") } }
                }
                if !recap.tripleDoubles.isEmpty {
                    TVShelf("Triple-doubles") { ForEach(recap.tripleDoubles) { card($0, figure: "\($0.points)", unit: "PTS") } }
                }
                if recap.rebounder != nil || recap.passer != nil {
                    TVShelf("On the boards and at the point") {
                        if let player = recap.rebounder { card(player, figure: "\(player.rebounds)", unit: "REB") }
                        if let player = recap.passer { card(player, figure: "\(player.assists)", unit: "AST") }
                    }
                }
                if !recap.close.isEmpty {
                    TVShelf("Down to the wire") { ForEach(recap.close) { TVScoreCard(score: TVScore(game: $0, route: .game($0.id)), sport: .nba) } }
                }
                TVShelf("All the games") { ForEach(recap.games) { TVScoreCard(score: TVScore(game: $0, route: .game($0.id)), sport: .nba) } }
            } else {
                TVLoading()
            }
        }
        .task(id: day) {
            await model.load(day)
            await model.fetchNight(day)
        }
    }

    private func card(_ player: Performance, figure: String, unit: String) -> some View {
        NavigationLink(value: player.athlete.isEmpty ? Route.game(player.game) : Route.player(player.athlete)) {
            VStack(spacing: 10) {
                Headshot(url: URL(string: "https://a.espncdn.com/i/headshots/nba/players/full/\(player.athlete).png"), size: 150)
                Text(player.name).font(.callout.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(figure).font(.title3.weight(.bold)).monospacedDigit()
                    Text(unit).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                }
                Text(player.line).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                HStack(spacing: 8) {
                    Logo(player.team, size: 30)
                    Text(player.won ? "Won" : "Lost").font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding(22)
            .frame(width: 340, height: 400)
        }
        .buttonStyle(.card)
    }
}

/// An article, set for reading from across the room: its picture, its title, and its text a paragraph at a time.
struct TVArticlePage: View {
    let article: Article
    @Environment(AppModel.self) private var model
    @State private var blocks: [ArticleBlock] = []
    @State private var failed = false

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 26) {
                if let image = article.image {
                    Color.white.opacity(0.06)
                        .aspectRatio(16 / 9, contentMode: .fit)
                        .overlay {
                            AsyncImage(url: image) { phase in
                                if let picture = phase.image { picture.resizable().scaledToFill() }
                            }
                        }
                        .clipShape(.rect(cornerRadius: TVLayout.radius))
                }
                VStack(alignment: .leading, spacing: 12) {
                    Text([article.source, article.kind].filter { !$0.isEmpty }.joined(separator: " · ")).font(.callout.weight(.bold)).foregroundStyle(.tint)
                    Text(article.title).font(.title2.weight(.bold))
                    Text([article.byline, blocks.isEmpty ? "" : "\(ArticleHTML.minutes(blocks)) min read"].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.callout).foregroundStyle(.secondary)
                }
                if blocks.isEmpty {
                    if failed {
                        ContentUnavailableView("Couldn't load the article", systemImage: "wifi.slash")
                    } else {
                        ProgressView().frame(maxWidth: .infinity, minHeight: 300)
                    }
                }
                ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                    TVParagraph { view(block) }
                }
            }
            .frame(width: 1200)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 60)
        }
        .toolbar(.hidden, for: .navigationBar)
        .task(id: article.id) { await load() }
    }

    private func load() async {
        failed = false
        guard let loaded = await model.story(article), let body = loaded.body else {
            failed = true
            return
        }
        var parsed = ArticleHTML.blocks(body)
        // The picture that opens the text is already on top of the page.
        if case .image(let url, _)? = parsed.first, article.image.map({ News.samePicture(url, $0) }) ?? true { parsed.removeFirst() }
        blocks = parsed
        failed = parsed.isEmpty
    }

    private func text(_ spans: [ArticleSpan]) -> Text {
        var whole = AttributedString()
        for span in spans {
            var piece = AttributedString(span.text)
            var intent: InlinePresentationIntent = []
            if span.bold { intent.insert(.stronglyEmphasized) }
            if span.italic { intent.insert(.emphasized) }
            if !intent.isEmpty { piece.inlinePresentationIntent = intent }
            whole += piece
        }
        return Text(whole)
    }

    @ViewBuilder private func view(_ block: ArticleBlock) -> some View {
        switch block {
        case .heading(let spans): text(spans).font(.title3.weight(.bold))
        case .paragraph(let spans): text(spans).font(.body).lineSpacing(10)
        case .quote(let spans): text(spans).font(.body).italic().lineSpacing(10).foregroundStyle(.secondary).padding(.leading, 30)
        case .item(let spans):
            HStack(alignment: .firstTextBaseline, spacing: 16) {
                Text("•").foregroundStyle(.tint)
                text(spans).font(.body).lineSpacing(10)
            }
        case .image(let url, let caption):
            VStack(alignment: .leading, spacing: 10) {
                AsyncImage(url: url) { phase in
                    if let picture = phase.image { picture.resizable().scaledToFit().clipShape(.rect(cornerRadius: 16)) }
                }
                if !caption.isEmpty { Text(caption).font(.caption).foregroundStyle(.secondary) }
            }
        case .video(_, let link):
            Button { Task { await Links.open(link) } } label: { Label("Play the video", systemImage: "play.fill") }
        case .embed:
            Label("A graphic of the web, not shown on Apple TV", systemImage: "chart.bar.doc.horizontal").font(.callout).foregroundStyle(.secondary)
        case .rule:
            Divider()
        }
    }
}

/// A piece of an article: the remote goes from one to the next, which is how the page scrolls.
private struct TVParagraph<Content: View>: View {
    @ViewBuilder var content: Content
    @FocusState private var focused: Bool

    var body: some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 24)
            .padding(.vertical, 10)
            .background(.white.opacity(focused ? 0.1 : 0), in: .rect(cornerRadius: 16))
            .focusable()
            .focused($focused)
    }
}
