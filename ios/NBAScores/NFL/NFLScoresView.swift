import LeagueKit
import NBAKit
import NFLKit
import SwiftUI

/// The games of a week: a strip of weeks on top, and the weeks side by side under it.
struct NFLScoresView: View {
    @Environment(AppModel.self) private var model
    @Environment(NFLModel.self) private var nfl
    @State private var page = ScrollPosition(idType: String.self)
    @State private var pickingWeek = false

    var body: some View {
        VStack(spacing: 0) {
            header
            if nfl.weeks.isEmpty {
                LoadingView(failed: !nfl.failedWeeks.isEmpty) { await nfl.fetchCurrent() }
                    .frame(maxHeight: .infinity)
            } else {
                WeekStrip()
                if let board = nfl.college { CollegeFilterMenu(board: board) }
                pager
            }
        }
        .background(Theme.page)
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $pickingWeek) { WeekPicker().tint(model.sport.tint) }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Button { pickingWeek = true } label: {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(nfl.week(nfl.viewWeek)?.title ?? nfl.sport.name)
                        .font(.largeTitle.weight(.bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .contentTransition(.numericText())
                    Image(systemName: "chevron.down")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.secondary)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .disabled(nfl.weeks.isEmpty)
            Spacer()
            if !nfl.currentWeek.isEmpty, !nfl.viewingCurrent {
                Button("This week") { withAnimation { nfl.go(to: nfl.currentWeek) } }
                    .buttonStyle(.glass)
                    .transition(.opacity.combined(with: .scale(scale: 0.9)))
            }
            SportMenu().buttonStyle(.glass).buttonBorderShape(.circle)
            SpoilerToggle()
        }
        .animation(.snappy, value: nfl.viewingCurrent)
        .padding(.horizontal, Theme.margin + 4)
        .padding(.top, 10)
        .frame(minHeight: 52)
    }

    private var pager: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(nfl.weeks) { week in
                    WeekPage(week: week).containerRelativeFrame(.horizontal)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollIndicators(.hidden)
        .scrollPosition($page)
        .clipShape(WeekClip())
        .onAppear { page.scrollTo(id: nfl.viewWeek) }
        // A swipe changes the week; a week picked elsewhere moves the pages.
        .onChange(of: page.viewID(type: String.self)) { _, week in
            if let week, week != nfl.viewWeek { nfl.go(to: week) }
        }
        .onChange(of: nfl.viewWeek) { _, week in
            if page.viewID(type: String.self) != week { page.scrollTo(id: week) }
        }
        .sensoryFeedback(.selection, trigger: nfl.viewWeek)
    }
}

/// Cuts what goes past the sides, and nothing above or below.
private struct WeekClip: Shape {
    func path(in rect: CGRect) -> Path {
        Path(rect.insetBy(dx: 0, dy: -4000))
    }
}

/// The weeks of the season in a row; the week on screen stays in the middle.
private struct WeekStrip: View {
    @Environment(NFLModel.self) private var nfl

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                LazyHStack(spacing: 2) {
                    ForEach(nfl.weeks) { week in
                        Button { withAnimation(.snappy) { nfl.go(to: week.id) } } label: {
                            WeekCell(week: week, selected: week.id == nfl.viewWeek, current: week.id == nfl.currentWeek)
                        }
                        .buttonStyle(.plain)
                        .id(week.id)
                    }
                }
                .padding(.horizontal, Theme.margin)
            }
            .scrollIndicators(.hidden)
            .frame(height: 64)
            .clipped()
            .onAppear { proxy.scrollTo(nfl.viewWeek, anchor: .center) }
            .onChange(of: nfl.viewWeek) { _, week in
                withAnimation(.snappy) { proxy.scrollTo(week, anchor: .center) }
            }
        }
    }
}

/// A week in the strip: the date of its Sunday above its number, as a day has its weekday above its date.
private struct WeekCell: View {
    let week: NFLWeek
    let selected: Bool
    let current: Bool

    var body: some View {
        VStack(spacing: 5) {
            Text(current ? "NOW" : NFLDates.short.string(from: week.sunday).uppercased())
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(current ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                .lineLimit(1)
                .fixedSize()
            Text(week.short)
                .font(.system(size: week.short.count > 2 ? 12 : 17, weight: selected ? .bold : .medium))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(selected ? AnyShapeStyle(.white) : week.type == 2 ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
                .frame(width: 36, height: 36)
                .background(selected ? AnyShapeStyle(.tint) : AnyShapeStyle(.clear), in: .circle)
        }
        .frame(width: 48)
        .contentShape(.rect)
        .accessibilityLabel(week.label)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// How the NFL's pages write a date, in the user's time zone.
enum NFLDates {
    /// "20 Dec"
    static let short = formatter("d MMM")
    /// "Sunday 20 Dec"
    static let day = formatter("EEEE d MMM")
    /// "Sun 20 Dec"
    static let brief = formatter("EEE d MMM")
    /// "Sun 20 Dec 2025"
    static let full = formatter("EEE d MMM yyyy")

    private static func formatter(_ format: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = format
        return formatter
    }

    /// "17 – 21 Dec", "30 Dec – 4 Jan": the days a week is played on.
    static func span(_ games: [NFLGame]) -> String {
        guard let first = games.first?.game.date, let last = games.last?.game.date else { return "" }
        let (a, b) = (short.string(from: first), short.string(from: last))
        if a == b { return a }
        let sameMonth = a.split(separator: " ").last == b.split(separator: " ").last
        return "\(sameMonth ? String(a.split(separator: " ")[0]) : a) – \(b)"
    }
}

/// Every week of the season in a list, to jump anywhere in it.
private struct WeekPicker: View {
    @Environment(NFLModel.self) private var nfl
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                List {
                    ForEach([1, 2, 3], id: \.self) { type in
                        let weeks = nfl.weeks.filter { $0.type == type }
                        if !weeks.isEmpty {
                            Section(type == 1 ? "Preseason" : type == 2 ? "Regular season" : nfl.college == nil ? "Playoffs" : "Postseason") {
                                ForEach(weeks) { week in
                                    Button { pick(week.id) } label: {
                                        HStack {
                                            Text(week.label).foregroundStyle(.primary)
                                            if week.id == nfl.currentWeek {
                                                Text("Now").font(.caption.weight(.bold)).foregroundStyle(.tint)
                                            }
                                            Spacer()
                                            Text(NFLDates.short.string(from: week.sunday))
                                                .font(.subheadline).monospacedDigit().foregroundStyle(.secondary)
                                            if week.id == nfl.viewWeek {
                                                Image(systemName: "checkmark").font(.subheadline.weight(.semibold)).foregroundStyle(.tint)
                                            }
                                        }
                                    }
                                    .id(week.id)
                                }
                            }
                        }
                    }
                }
                .onAppear { proxy.scrollTo(nfl.viewWeek, anchor: .center) }
            }
            .navigationTitle("Go to a week")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("This week") { pick(nfl.currentWeek) }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .sheetRoom()
    }

    private func pick(_ week: String) {
        nfl.go(to: week)
        dismiss()
    }
}

/// One week: its games day by day, then the teams that rest. A college league lists the games its
/// filter keeps, the favourite teams' first.
private struct WeekPage: View {
    let week: NFLWeek
    @Environment(AppModel.self) private var model
    @Environment(NFLModel.self) private var nfl

    /// The week whose summary this page leads to.
    private var recap: String? {
        if nfl.games[week.id]?.contains(where: { $0.game.state == .post }) == true { return week.id }
        return week.id == nfl.currentWeek ? nfl.recapWeek : nil
    }

    var body: some View {
        ScrollView {
            // What stood out in the week, a tap away: this week's once a game of it is over, and until
            // then last week's on top of the week to come.
            if let told = recap {
                NFLWeekLink(week: told).padding(.horizontal, Theme.margin).padding(.top, 2).padding(.bottom, 6)
            }
            // The news of the league, which give results away: not in no-spoiler mode.
            if week.id == nfl.currentWeek, !nfl.headlines.isEmpty, !model.noSpoilers {
                HeadlineStrip(articles: nfl.headlines).padding(.top, 2).padding(.bottom, 4)
            }
            if let games = nfl.listed(week.id) {
                if games.isEmpty {
                    ContentUnavailableView("No games", systemImage: "moon.zzz",
                                           description: Text(nfl.games[week.id]?.isEmpty == false
                                               ? "No game of \(week.label) among the ones shown. Pick other games above."
                                               : "Nothing is scheduled for \(week.label) yet."))
                        .padding(.top, 60)
                } else {
                    let mine = nfl.college == nil ? [] : games.filter { model.isFavorite(team: $0.game.away.team.id) || model.isFavorite(team: $0.game.home.team.id) }
                    LazyVStack(spacing: 10) {
                        if !mine.isEmpty {
                            dayTitle("Your teams")
                            ForEach(mine) { NFLGameCard(game: $0) }
                        }
                        ForEach(days(games.filter { !mine.contains($0) }), id: \.day) { day in
                            dayTitle(NFLDates.day.string(from: day.day))
                            ForEach(day.games) { NFLGameCard(game: $0) }
                        }
                        if let byes = nfl.byes[week.id], !byes.isEmpty { ByeRow(teams: byes) }
                    }
                    .padding(.horizontal, Theme.margin)
                    .padding(.bottom, 24)
                }
            } else {
                LoadingView(failed: nfl.failedWeeks.contains(week.id)) { await nfl.load(week.id, force: true) }
                    .padding(.top, 40)
            }
        }
        .refreshable { await nfl.load(week.id, force: true) }
        .task(id: week.id) { await nfl.load(week.id) }
    }

    private func dayTitle(_ text: String) -> some View {
        Text(text)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4)
            .padding(.top, 6)
    }

    /// The games day by day. The colleges' postseason is one week of six: the days to come first, from
    /// today, then the days played, the latest first.
    private func days(_ games: [NFLGame]) -> [(day: Date, games: [NFLGame])] {
        let days = games.byDay()
        guard nfl.college != nil, week.type == 3 else { return days }
        let today = Calendar.current.startOfDay(for: Date())
        return days.filter { $0.day >= today } + days.filter { $0.day < today }.reversed()
    }
}

/// The teams that do not play in a week: each has one week of rest in the season.
private struct ByeRow: View {
    let teams: [TeamRef]
    @Environment(NFLModel.self) private var nfl

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Caption("On bye")
            Flow(spacing: 14) {
                ForEach(teams, id: \.id) { team in
                    PaneLink(value: nfl.route(.team(team.id))) {
                        HStack(spacing: 6) {
                            Logo(url: team.logo, size: 24)
                            Text(team.shortName ?? team.name).font(.subheadline)
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .card()
        .padding(.top, 8)
    }
}

/// A game of the week: the two teams on the left, and on the right its status with what goes with it.
struct NFLGameCard: View {
    let game: NFLGame
    @Environment(AppModel.self) private var model
    @Environment(NFLModel.self) private var nfl
    @Environment(\.pane) private var pane

    private static let sideWidth: CGFloat = 80

    /// In no-spoiler mode, the result stays hidden until it is asked for on the game's page.
    private var hidden: Bool { model.spoils(game.game) }

    var body: some View {
        PaneLink(value: nfl.route(.game(game.id))) {
            VStack(alignment: .leading, spacing: 8) {
                marks
                HStack(spacing: 12) {
                    VStack(spacing: 8) {
                        TeamRow(game: game.game, side: game.game.away, hidden: hidden, marker: ball(game.game.away))
                        TeamRow(game: game.game, side: game.game.home, hidden: hidden, marker: ball(game.game.home))
                    }
                    Rectangle().fill(.separator).frame(width: 1).padding(.vertical, 2)
                    side.frame(width: NFLGameCard.sideWidth)
                }
                if !hidden, let situation = game.situation, !situation.downDistance.isEmpty {
                    Text(situation.downDistance)
                        .font(.caption.weight(.medium))
                        .monospacedDigit()
                        .foregroundStyle(situation.redZone ? AnyShapeStyle(Theme.live) : AnyShapeStyle(.secondary))
                }
            }
            .padding(.vertical, 12)
            .padding(.horizontal, 14)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .background(Theme.card, in: .rect(cornerRadius: Theme.cardRadius))
        .overlay {
            if pane?.selected == nfl.route(.game(game.id)) {
                RoundedRectangle(cornerRadius: Theme.cardRadius).strokeBorder(.tint, lineWidth: 2)
            }
        }
        // Above the link, so that a tap on it does not open the game.
        .overlay(alignment: .bottomTrailing) {
            if game.game.state == .post {
                RecapButton(busy: nfl.openingRecap == game.id, hint: NFLGameCard.recapHint) {
                    Task { await nfl.openRecap(game.id) }
                }
                .frame(width: NFLGameCard.sideWidth)
                .padding(.trailing, 14)
                .padding(.bottom, 12)
            }
        }
    }

    static let recapHint = "Opens the game's highlights on YouTube"

    /// The ball, beside the team that has it while the game is played.
    private func ball(_ side: Side) -> String? {
        guard !hidden, let situation = game.situation, situation.possession == side.team.id else { return nil }
        return "american.football.fill"
    }

    /// Above the teams: the night the league watches or the round of the playoffs, and what makes a
    /// game to come stand out.
    @ViewBuilder private var marks: some View {
        let early = Tonight.decentHour(game.game)
        let reasons = Kickoff.reasons(game, divisions: nfl.divisions)
        let note = game.primeTime ?? game.game.note
        if early || !reasons.isEmpty || !note.isEmpty {
            HStack(spacing: 6) {
                if !note.isEmpty {
                    Text(note).font(.caption.weight(.medium)).foregroundStyle(.secondary).lineLimit(1)
                }
                if early { GameMark(text: "Early kick-off", symbol: "clock", color: .green) }
                ForEach(reasons, id: \.self) { GameMark(text: $0, symbol: nil, color: model.sport.tint) }
                Spacer(minLength: 0)
            }
        }
    }

    private var side: some View {
        VStack(spacing: 4) {
            GameStatus(game: game.game, hidden: hidden)
            // The room of the recap button, which sits above the link.
            if game.game.state == .post { RecapButton {}.hidden() }
            if !game.game.network.isEmpty, game.game.state != .post {
                Text(game.game.network).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
            }
            FrenchChannel(game: game.game, sport: nfl.sport)
            if game.game.state == .pre, !game.game.odds.isEmpty {
                Text(game.game.odds).font(.caption2).monospacedDigit().foregroundStyle(.tertiary).lineLimit(1)
            }
        }
        .minimumScaleFactor(0.8)
        .frenchGuide(for: game.game)
    }
}
