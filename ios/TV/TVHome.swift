import NBAKit
import SwiftUI

/// Where a sport's home leads that is not a page of the iPhone app's: its tables.
enum TVPlace: Hashable {
    case tables(Sport)
    case teams(Sport)
}

/// The home of a sport: its scores, its news, the favourites, and the ways to its tables and its teams.
struct TVHome: View {
    let sport: Sport
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var phase

    var body: some View {
        let board = model.board(sport)
        let news = model.news(sport)
        let clubs = model.clubs(sport)
        TVPage {
            TVScores(sport: sport, board: board)
            if !news.isEmpty, !model.noSpoilers {
                TVShelf("Latest news") {
                    ForEach(news.prefix(12)) { TVArticleCard(article: $0) }
                }
            }
            if model.sport == sport, !model.favorites.isEmpty {
                TVShelf("Favourites") {
                    ForEach(model.favorites) { TVPersonCard(result: $0) }
                }
            }
            TVShelf("Explore") {
                TVTile(title: "Standings", symbol: "list.number", value: TVPlace.tables(sport))
                if !clubs.isEmpty {
                    TVTile(title: "Teams", symbol: "shield.lefthalf.filled", value: TVPlace.teams(sport))
                }
            }
        }
        .task(id: Watch(phase: phase, sport: sport)) {
            guard phase == .active else { return }
            await model.watch(sport)
        }
        .task(id: board.stop) { if board.games == nil, !board.stop.isEmpty { await board.load() } }
    }

    private struct Watch: Hashable {
        let phase: ScenePhase
        let sport: Sport
    }
}

/// The scores of a day or of a week, in a shelf, with the ways to another one above it.
struct TVScores: View {
    let sport: Sport
    let board: TVBoard
    @Environment(AppModel.self) private var model
    /// The game the remote is on.
    @FocusState private var lead: String?

    var body: some View {
        @Bindable var model = model
        TVShelf(title: board.title, subtitle: subtitle) {
            HStack(spacing: 16) {
                Button { if let previous = board.previous { board.go(previous) } } label: { Image(systemName: "chevron.left") }
                    .disabled(board.previous == nil)
                    .accessibilityLabel("Previous")
                if !board.current {
                    Button(board.latestName) { board.latest() }
                }
                Button { if let next = board.next { board.go(next) } } label: { Image(systemName: "chevron.right") }
                    .disabled(board.next == nil)
                    .accessibilityLabel("Next")
                Menu {
                    Picker("Go to", selection: Binding(get: { board.stop }, set: { board.go($0) })) {
                        ForEach(nearby, id: \.id) { Text($0.label).tag($0.id) }
                    }
                } label: {
                    Image(systemName: "calendar")
                }
                .accessibilityLabel("Go to")
                Button { model.noSpoilers.toggle() } label: {
                    Image(systemName: model.noSpoilers ? "eye.slash.fill" : "eye")
                }
                .accessibilityLabel(model.noSpoilers ? "Show the results" : "Hide the results")
                // The colleges are too many for a day's shelf: the ranked teams, a conference, or all of them.
                if let board = model.store(for: sport)?.college { TVCollegeFilter(board: board) }
            }
        } content: {
            if let brief = board.brief { TVBriefCard(title: brief.title, subtitle: brief.subtitle, route: brief.route) }
            if let games = board.games {
                if games.isEmpty {
                    TVEmptyCard(text: "No games")
                } else {
                    // The remote starts on the first game, not on the buttons above the shelf.
                    ForEach(games) { score in
                        TVScoreCard(score: score, sport: sport).focused($lead, equals: score.id)
                    }
                }
            } else if board.failed {
                TVEmptyCard(text: "Couldn't reach ESPN")
            } else {
                TVEmptyCard(text: "").overlay { ProgressView() }
            }
        }
        .defaultFocus($lead, board.games?.first?.id, priority: .userInitiated)
    }

    private var subtitle: String {
        guard let games = board.games, !games.isEmpty else { return "" }
        let live = games.count { $0.game.state == .live }
        let count = games.count == 1 ? "1 game" : "\(games.count) games"
        return live > 0 ? "\(count) · \(live) live" : count
    }

    /// The stops a menu can hold: a fortnight around the day on screen, or a whole season of weeks.
    private var nearby: [(id: String, label: String)] {
        guard board.stops.count > 40, let index = board.stops.firstIndex(where: { $0.id == board.stop }) else { return board.stops }
        return Array(board.stops[max(index - 10, 0)..<min(index + 11, board.stops.count)])
    }
}

/// Which college games the shelf shows.
struct TVCollegeFilter: View {
    let board: CollegeBoard

    var body: some View {
        Menu {
            Picker("Games", selection: Binding(get: { board.filter }, set: { board.filter = $0 })) {
                Text(board.title(.top25)).tag(CollegeFilter.top25)
                Text(board.title(.everyone)).tag(CollegeFilter.everyone)
                ForEach(board.conferences, id: \.id) { conference in
                    Text(board.title(.conference(conference.id))).tag(CollegeFilter.conference(conference.id))
                }
            }
        } label: {
            Label(board.title(board.filter), systemImage: "line.3.horizontal.decrease")
        }
        .task { await board.fetchConferences() }
    }
}

/// A game: the two teams and their scores, its clock, and where it is shown.
struct TVScoreCard: View {
    let score: TVScore
    let sport: Sport
    @Environment(AppModel.self) private var model
    @Environment(FrenchTVStore.self) private var tv

    static let size = CGSize(width: 520, height: 280)

    var body: some View {
        let game = score.game
        let hidden = model.spoils(game)
        NavigationLink(value: score.route) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    TVGameStatus(game: game, hidden: hidden)
                    Spacer(minLength: 8)
                    if !game.note.isEmpty {
                        Text(game.note).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                side(game.away, game: game, hidden: hidden)
                side(game.home, game: game, hidden: hidden)
                Spacer(minLength: 0)
                Text(footer(game)).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            .padding(26)
            .frame(width: TVScoreCard.size.width, height: TVScoreCard.size.height, alignment: .topLeading)
        }
        .buttonStyle(.card)
        .task(id: game.id) { await tv.load(for: game) }
    }

    private func side(_ side: Side, game: Game, hidden: Bool) -> some View {
        let lost = !hidden && game.lost(side)
        return HStack(spacing: 16) {
            Logo(side.team, size: 56)
            if let rank = side.rank {
                Text("\(rank)").font(.callout).monospacedDigit().foregroundStyle(.secondary)
            }
            Text(side.team.name).font(.headline).lineLimit(1).minimumScaleFactor(0.7)
            if model.isFavorite(team: side.team.id) {
                Image(systemName: "star.fill").font(.caption2).foregroundStyle(.yellow)
            }
            if !hidden, !side.record.isEmpty {
                Text(side.record).font(.caption).monospacedDigit().foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 8)
            if hidden {
                Text("–").font(.title3).foregroundStyle(.tertiary)
            } else if game.state != .pre, let points = side.score {
                Text("\(points)").font(.title3.weight(lost ? .regular : .bold)).monospacedDigit()
            }
        }
        .opacity(lost ? 0.6 : 1)
    }

    /// The network, the French channel that shows it live, and the line before it starts.
    private func footer(_ game: Game) -> String {
        var parts: [String] = []
        if !game.network.isEmpty, game.state != .post { parts.append(game.network) }
        if let channel = tv.channels(for: game, sport: sport).first { parts.append("🇫🇷 \(channel)") }
        if game.state == .pre, !game.odds.isEmpty { parts.append(game.odds) }
        if parts.isEmpty, !game.venue.isEmpty { parts.append(game.venue) }
        return parts.joined(separator: " · ")
    }
}

/// The start time, the live clock in red, or the final line.
struct TVGameStatus: View {
    let game: Game
    var hidden = false
    var font = Font.callout

    var body: some View {
        if game.state == .live {
            HStack(spacing: 8) {
                Circle().fill(.red).frame(width: 12, height: 12)
                Text(hidden ? "Live" : text).font(font.weight(.bold)).foregroundStyle(.red).monospacedDigit()
            }
            .lineLimit(1)
        } else {
            Text(hidden ? "Final" : text)
                .font(font.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(game.state == .pre ? .primary : .secondary)
                .lineLimit(1)
        }
    }

    private var text: String {
        switch game.status {
        case .tipoff(let date): date.formatted(date: .omitted, time: .shortened)
        case .text(let text): text
        }
    }
}

/// The way to what stood out the night before.
struct TVBriefCard: View {
    let title: String
    let subtitle: String
    let route: Route

    var body: some View {
        NavigationLink(value: route) {
            VStack(alignment: .leading, spacing: 12) {
                Image(systemName: "moon.stars.fill").font(.title2).foregroundStyle(.white)
                Spacer(minLength: 0)
                Text(title).font(.headline).foregroundStyle(.white)
                Text(subtitle).font(.callout).foregroundStyle(.white.opacity(0.75))
            }
            .padding(26)
            .frame(width: 360, height: TVScoreCard.size.height, alignment: .topLeading)
            .background(LinearGradient(colors: [.indigo, .purple], startPoint: .topLeading, endPoint: .bottomTrailing))
        }
        .buttonStyle(.card)
    }
}

/// Stands in a shelf with nothing to show.
struct TVEmptyCard: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.headline)
            .foregroundStyle(.secondary)
            .frame(width: TVScoreCard.size.width, height: TVScoreCard.size.height)
            .modifier(TVPane())
    }
}

/// An article: its picture, where it comes from, and its title.
struct TVArticleCard: View {
    let article: Article

    var body: some View {
        NavigationLink(value: Route.article(article)) {
            VStack(alignment: .leading, spacing: 0) {
                Color.white.opacity(0.06)
                    .frame(width: 480, height: 270)
                    .overlay {
                        AsyncImage(url: article.image) { phase in
                            if let picture = phase.image { picture.resizable().scaledToFill() }
                        }
                    }
                    .clipped()
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Text(article.source).font(.caption.weight(.bold)).foregroundStyle(.tint)
                        if let date = article.published {
                            Text(date, format: .relative(presentation: .named)).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Text(article.title).font(.callout.weight(.semibold)).lineLimit(3).multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                }
                .padding(20)
                .frame(width: 480, height: 190, alignment: .topLeading)
            }
        }
        .buttonStyle(.card)
    }
}

/// A team or a player kept as a favourite, or found by the search.
struct TVPersonCard: View {
    let result: SearchResult
    /// A found one that is opened goes to the top of the recent ones.
    var remember = false
    @Environment(AppModel.self) private var model

    var body: some View {
        NavigationLink(value: model.route(result)) {
            VStack(spacing: 14) {
                switch result.kind {
                case .team, .coach: Logo(url: result.image, size: 130).frame(width: 160, height: 160)
                case .player: Headshot(url: result.image, size: 160)
                }
                VStack(spacing: 2) {
                    Text(result.name).font(.callout.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                    Text(result.subtitle.isEmpty ? " " : result.subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            .padding(22)
            .frame(width: 280, height: 300)
        }
        .buttonStyle(.card)
        .simultaneousGesture(TapGesture().onEnded { if remember { model.remember(result) } })
    }
}

/// A large button of a shelf: the way to a part of the sport.
struct TVTile<Value: Hashable>: View {
    let title: String
    let symbol: String
    let value: Value

    var body: some View {
        NavigationLink(value: value) {
            VStack(alignment: .leading, spacing: 0) {
                Image(systemName: symbol).font(.title2).foregroundStyle(.tint)
                Spacer(minLength: 0)
                Text(title).font(.headline)
            }
            .padding(26)
            .frame(width: 360, height: 200, alignment: .topLeading)
        }
        .buttonStyle(.card)
    }
}

/// The teams of a league, in a grid.
struct TVTeamsPage: View {
    let sport: Sport
    @Environment(AppModel.self) private var model

    var body: some View {
        TVPage {
            TVHeading("Teams", subtitle: sport.name).padding(.top, 40)
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(250), spacing: 44), count: 6), spacing: 50) {
                ForEach(model.clubs(sport), id: \.team.id) { club in
                    NavigationLink(value: club.route) {
                        VStack(spacing: 12) {
                            Logo(url: club.team.logo, size: 120)
                            Text(club.team.shortName ?? club.team.name).font(.callout.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                        }
                        .padding(20)
                        .frame(width: 250, height: 230)
                    }
                    .buttonStyle(.card)
                }
            }
            .tvMargins()
        }
    }
}
