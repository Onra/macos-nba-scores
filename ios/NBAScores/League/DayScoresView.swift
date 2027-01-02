import NBAKit
import SwiftUI

/// The games of a day, for a league whose scores go by the day: a strip of dates on top, and the days
/// side by side under it. What a day's page holds is the league's.
struct DayScoresView<Page: View>: View {
    let store: DailyStore
    @ViewBuilder let page: (String) -> Page
    @Environment(AppModel.self) private var model
    @State private var position = ScrollPosition(idType: String.self)
    @State private var pickingDay = false

    var body: some View {
        VStack(spacing: 0) {
            header
            if store.days.isEmpty {
                LoadingView(failed: !store.failedDays.isEmpty) { await store.fetchCurrent() }
                    .frame(maxHeight: .infinity)
            } else {
                strip
                if let board = store.college { CollegeFilterMenu(board: board) }
                pager
            }
        }
        .background(Theme.page)
        .toolbar(.hidden, for: .navigationBar)
        .panel(isPresented: $pickingDay) { LeagueDayPicker(store: store).tint(model.sport.tint) }
    }

    /// "September", with its year when it is not this one's.
    private var title: String {
        guard !store.viewDay.isEmpty else { return store.sport.name }
        let month = GameDay.month(store.viewDay)
        return store.viewDay.prefix(4) == DailyStore.today.prefix(4) ? String(month.dropLast(5)) : month
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Button { pickingDay = true } label: {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(title)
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
            .buttonStyle(.flat)
            .disabled(store.days.isEmpty)
            Spacer()
            if !store.currentDay.isEmpty, !store.viewingCurrent {
                // Between two seasons the scores open on the last day that had games, which is not today.
                Button(store.currentDay == DailyStore.today ? "Today" : "Latest") { withAnimation { store.go(to: store.currentDay) } }
                    .buttonStyle(.pill)
                    .transition(.opacity.combined(with: .scale(scale: 0.9)))
            }
            SportMenu().buttonStyle(.pill).buttonBorderShape(.circle)
            SpoilerToggle()
        }
        .animation(.snappy, value: store.viewingCurrent)
        .padding(.horizontal, Theme.margin + 4)
        .padding(.top, 10)
        .frame(minHeight: 52)
    }

    private var strip: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                LazyHStack(spacing: 2) {
                    ForEach(store.days, id: \.self) { day in
                        Button { withAnimation(.snappy) { store.go(to: day) } } label: {
                            DayCell(day: day, selected: day == store.viewDay, today: day == DailyStore.today,
                                    playing: store.gameDays.contains(day), month: store.sparse)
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
            .onAppear { proxy.scrollTo(store.viewDay, anchor: .center) }
            .onChange(of: store.viewDay) { _, day in
                withAnimation(.snappy) { proxy.scrollTo(day, anchor: .center) }
            }
        }
    }

    private var pager: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(store.days, id: \.self) { day in
                    page(day).containerRelativeFrame(.horizontal)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollIndicators(.hidden)
        .scrollPosition($position)
        .clipShape(DayClip())
        .onAppear { position.scrollTo(id: store.viewDay) }
        .onChange(of: position.viewID(type: String.self)) { _, day in
            if let day, day != store.viewDay { store.go(to: day) }
        }
        .onChange(of: store.viewDay) { _, day in
            if position.viewID(type: String.self) != day { position.scrollTo(id: day) }
        }
        .sensoryFeedback(.selection, trigger: store.viewDay)
    }
}

/// Cuts what goes past the sides, and nothing above or below.
private struct DayClip: Shape {
    func path(in rect: CGRect) -> Path {
        Path(rect.insetBy(dx: 0, dy: -4000))
    }
}

/// A calendar, to jump anywhere in the season.
private struct LeagueDayPicker: View {
    let store: DailyStore
    @Environment(\.dismiss) private var dismiss
    @State private var date = Date()

    var body: some View {
        #if os(tvOS)
        TVDayPicker(days: store.days, selected: store.viewDay, current: store.currentDay,
                    latest: store.currentDay == DailyStore.today ? "Today" : "Latest") { store.go(to: $0) }
        #else
        NavigationStack {
            DatePicker("Day", selection: $date, in: range, displayedComponents: .date)
                .datePickerStyle(.graphical)
                .padding(.horizontal)
                .navigationTitle("Go to a day")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(store.currentDay == DailyStore.today ? "Today" : "Latest") { pick(store.currentDay) }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { dismiss() }
                    }
                }
        }
        .presentationDetents([.medium, .large])
        .sheetRoom()
        .onAppear { date = DayPicker.date(store.viewDay) ?? Date() }
        .onChange(of: date) { _, picked in
            let key = DayPicker.key(picked)
            // Between two seasons there is no day to go to.
            if key != store.viewDay, store.days.contains(key) { pick(key) }
        }
        #endif
    }

    private func pick(_ day: String) {
        store.go(to: day)
        dismiss()
    }

    private var range: ClosedRange<Date> {
        let first = store.days.first.flatMap(DayPicker.date) ?? Date()
        let last = store.days.last.flatMap(DayPicker.date) ?? Date()
        return first...max(first, last)
    }
}
