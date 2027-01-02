import NBAKit
import SwiftUI

/// The games of a day: a strip of dates on top, and the days side by side under it.
struct ScoresView: View {
    @Environment(AppModel.self) private var model
    @State private var page = ScrollPosition(idType: String.self)
    @State private var pickingDay = false

    var body: some View {
        VStack(spacing: 0) {
            header
            if model.days.isEmpty {
                LoadingView(failed: !model.failedDays.isEmpty) { await model.fetchCurrent() }
                    .frame(maxHeight: .infinity)
            } else {
                DayStrip()
                pager
            }
        }
        .background(Theme.page)
        .toolbar(.hidden, for: .navigationBar)
        .panel(isPresented: $pickingDay) { DayPicker() }
    }

    /// "December": the month of the day on screen, with its year when it is not this one's, as the
    /// header also holds the way back to today and the no-spoiler switch.
    private var title: String {
        guard !model.viewDay.isEmpty else { return "Scores" }
        let month = GameDay.month(model.viewDay)
        return model.viewDay.prefix(4) == model.currentDay.prefix(4) ? String(month.dropLast(5)) : month
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Button { pickingDay = true } label: {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(title)
                        .font(.largeTitle.weight(.bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .contentTransition(.numericText())
                    Image(systemName: "chevron.down")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.secondary)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.flat)
            .disabled(model.days.isEmpty)
            Spacer()
            if !model.currentDay.isEmpty, !model.viewingCurrent {
                Button("Today") { withAnimation { model.go(to: model.currentDay) } }
                    .buttonStyle(.pill)
                    .transition(.opacity.combined(with: .scale(scale: 0.9)))
            }
            SportMenu().buttonStyle(.pill).buttonBorderShape(.circle)
            SpoilerToggle()
        }
        .animation(.snappy, value: model.viewingCurrent)
        .padding(.horizontal, Theme.margin + 4)
        .padding(.top, 10)
        .frame(minHeight: 52)
    }

    private var pager: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(model.days, id: \.self) { day in
                    DayPage(day: day).containerRelativeFrame(.horizontal)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollIndicators(.hidden)
        .scrollPosition($page)
        // The next day must not show beside this one, under what stands at the side of the screen
        // (the folded iPhone Duo keeps its clock and its tab bar there). The games still run under the tab bar.
        .clipShape(SideClip())
        .onAppear { page.scrollTo(id: model.viewDay) }
        // A swipe changes the day; a day picked elsewhere moves the pages.
        .onChange(of: page.viewID(type: String.self)) { _, day in
            if let day, day != model.viewDay { model.go(to: day) }
        }
        .onChange(of: model.viewDay) { _, day in
            if page.viewID(type: String.self) != day { page.scrollTo(id: day) }
        }
        .sensoryFeedback(.selection, trigger: model.viewDay)
    }
}

/// The dates of the season in a row; the day on screen stays in the middle.
struct DayStrip: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                LazyHStack(spacing: 2) {
                    ForEach(model.days, id: \.self) { day in
                        Button { withAnimation(.snappy) { model.go(to: day) } } label: {
                            DayCell(day: day, selected: day == model.viewDay, today: day == model.currentDay,
                                    playing: model.gameDays.contains(day))
                        }
                        .buttonStyle(.flat)
                        .id(day)
                    }
                }
                .padding(.horizontal, Theme.margin)
            }
            .scrollIndicators(.hidden)
            .frame(height: 64)
            .clipped()
            .onAppear { proxy.scrollTo(model.viewDay, anchor: .center) }
            .onChange(of: model.viewDay) { _, day in
                withAnimation(.snappy) { proxy.scrollTo(day, anchor: .center) }
            }
        }
    }
}

struct DayCell: View {
    let day: String
    let selected: Bool
    let today: Bool
    /// A day with a game; the others are dimmed.
    let playing: Bool
    /// The month stands above the day, in place of the day of the week: for days that do not follow
    /// one another.
    var month = false

    var body: some View {
        let parts = GameDay.parts(day)
        VStack(spacing: 5) {
            Text(today ? "TODAY" : month ? GameDay.month(day).prefix(3).uppercased() : parts.weekday.uppercased())
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(today ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
            Text("\(parts.day)")
                .font(.system(size: 17, weight: selected ? .bold : .medium))
                .monospacedDigit()
                .foregroundStyle(selected ? AnyShapeStyle(.white) : playing ? AnyShapeStyle(.primary) : AnyShapeStyle(.tertiary))
                .frame(width: 36, height: 36)
                .background(selected ? AnyShapeStyle(.tint) : AnyShapeStyle(.clear), in: .circle)
        }
        .frame(width: 46)
        .contentShape(.rect)
        .accessibilityLabel(GameDay.label(day))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// A calendar, to jump anywhere in the season.
struct DayPicker: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var date = Date()

    var body: some View {
        #if os(tvOS)
        TVDayPicker(days: model.days, selected: model.viewDay, current: model.currentDay) { model.go(to: $0) }
        #else
        NavigationStack {
            DatePicker("Day", selection: $date, in: range, displayedComponents: .date)
                .datePickerStyle(.graphical)
                .padding(.horizontal)
                .navigationTitle("Go to a day")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Today") { pick(model.currentDay) }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { dismiss() }
                    }
                }
        }
        .presentationDetents([.medium, .large])
        .sheetRoom()
        .onAppear { date = DayPicker.date(model.viewDay) ?? Date() }
        .onChange(of: date) { _, picked in
            let key = DayPicker.key(picked)
            if key != model.viewDay { pick(key) }
        }
        #endif
    }

    private func pick(_ day: String) {
        model.go(to: day)
        dismiss()
    }

    private var range: ClosedRange<Date> {
        let first = model.days.first.flatMap(DayPicker.date) ?? Date()
        let last = model.days.last.flatMap(DayPicker.date) ?? Date()
        return first...max(first, last)
    }

    /// The picker works in the user's calendar: a game day is the same day there, whatever the time zone.
    static func date(_ key: String) -> Date? {
        guard GameDay.isKey(key) else { return nil }
        let parts = DateComponents(year: Int(key.prefix(4)), month: Int(key.dropFirst(4).prefix(2)), day: Int(key.suffix(2)), hour: 12)
        return Calendar.current.date(from: parts)
    }

    static func key(_ date: Date) -> String {
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d%02d%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
}

/// One day: its games, the favourite teams' first.
struct DayPage: View {
    let day: String
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            if day == model.currentDay {
                // What stood out last night, a tap away.
                if let night = model.nightDay {
                    NightLink(day: night).padding(.horizontal, Theme.margin).padding(.top, 2).padding(.bottom, 10)
                }
                // The news of the league, which give results away: not in no-spoiler mode.
                if !model.headlines.isEmpty, !model.noSpoilers {
                    HeadlineStrip(articles: model.headlines).padding(.bottom, 10)
                }
            }
            if let games = model.ordered(day) {
                if games.isEmpty {
                    ContentUnavailableView("No games", systemImage: "moon.zzz",
                                           description: Text("Nothing is scheduled on \(GameDay.label(day))."))
                        .padding(.top, 60)
                } else {
                    LazyVStack(spacing: 10) {
                        Text(games.subtitle)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 4)
                        ForEach(games) { GameCard(game: $0) }
                    }
                    .padding(.horizontal, Theme.margin)
                    .padding(.top, 4)
                    .padding(.bottom, 24)
                }
            } else {
                LoadingView(failed: model.failedDays.contains(day)) { await model.load(day, force: true) }
                    .padding(.top, 40)
            }
        }
        .refreshable { await model.load(day, force: true) }
        .task(id: day) { await model.load(day) }
    }
}

/// Cuts what goes past the sides, and nothing above or below.
private struct SideClip: Shape {
    func path(in rect: CGRect) -> Path {
        Path(rect.insetBy(dx: 0, dy: -4000))
    }
}

/// The switch between the usual mode and no-spoiler mode, which hides the results of the last three days.
struct SpoilerToggle: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Button {
            withAnimation(.snappy) { model.noSpoilers.toggle() }
        } label: {
            Image(systemName: model.noSpoilers ? "eye.slash.fill" : "eye")
                .font(.body.weight(.semibold))
                .foregroundStyle(model.noSpoilers ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                .frame(width: 26, height: 26)
                .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(.pill)
        .buttonBorderShape(.circle)
        .sensoryFeedback(.selection, trigger: model.noSpoilers)
        .accessibilityLabel(model.noSpoilers ? "Show the results" : "Hide the results")
    }
}
