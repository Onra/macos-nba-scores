import NBAKit
import SwiftUI

/// The search: the favourites and the recent searches before a word is typed, then what it finds,
/// teams first.
struct SearchView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.pane) private var pane
    @FocusState private var focused: Bool

    var body: some View {
        @Bindable var model = model
        let typed = model.query.trimmingCharacters(in: .whitespaces).count >= 2
        ScrollView {
            VStack(spacing: 20) {
                #if os(macOS)
                // A Mac's window has no drawer under its title: the field is the first thing of the page.
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField(model.sport == .nba ? "Players, teams and coaches" : "Players and teams", text: $model.query)
                        .textFieldStyle(.plain)
                        .focused($focused)
                    if !model.query.isEmpty {
                        Button { model.query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                            .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(Theme.card, in: .capsule)
                #endif
                if typed { results } else { idle }
            }
            .padding(.horizontal, Theme.margin)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.immediately)
        .background(Theme.page)
        .navigationTitle("Search")
        .navigationBarTitleDisplayMode(.inline)
        #if os(iOS)
        .searchable(text: $model.query, placement: .navigationBarDrawer(displayMode: .always), prompt: model.sport == .nba ? "Players, teams and coaches" : "Players and teams")
        .searchFocused($focused)
        #endif
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { SportMenu() }
        }
        .autocorrectionDisabled()
        .onChange(of: model.searchFocus, initial: true) { focused = true }
        .task(id: model.sport) { await model.fetchPlayerIndex() }
    }

    // MARK: Before a word is typed

    @ViewBuilder private var idle: some View {
        let teams = model.favorites.filter { $0.kind == .team }
        let players = model.favorites.filter { $0.kind == .player }
        if model.favorites.isEmpty, model.recents.isEmpty {
            ContentUnavailableView {
                Label("Players and teams", systemImage: "magnifyingglass")
            } description: {
                Text(model.sport != .nba ? "Star a team or a player to keep it here."
                     : "Retired players and old franchise names too. Star a team or a player to keep it here.")
            }
            .padding(.top, 60)
        }
        if !model.favorites.isEmpty {
            VStack(spacing: 10) {
                SectionTitle("Favourites")
                if !teams.isEmpty {
                    ScrollView(.horizontal) {
                        HStack(spacing: 10) {
                            ForEach(teams) { team in
                                PaneLink(value: model.route(team)) {
                                    VStack(spacing: 6) {
                                        Logo(url: team.image, size: 44)
                                        Text(model.teamRef(team.target)?.shortName ?? team.name)
                                            .font(.caption.weight(.medium))
                                            .lineLimit(1)
                                    }
                                    .frame(width: 84, height: 88)
                                    .background(Theme.card, in: .rect(cornerRadius: 18))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                    .scrollClipDisabled()
                }
                if !players.isEmpty { list(players, remember: false) }
            }
        }
        if !model.recents.isEmpty {
            VStack(spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    SectionTitle("Recent")
                    Button("Clear") { withAnimation { model.clearRecents() } }
                        .font(.subheadline)
                        .padding(.trailing, 4)
                }
                list(model.recents, remember: false)
            }
        }
    }

    // MARK: Results

    @ViewBuilder private var results: some View {
        let teams = model.results.filter { $0.kind == .team }
        let players = model.results.filter { $0.kind == .player }
        let coaches = model.results.filter { $0.kind == .coach }
        if model.results.isEmpty {
            if model.searching {
                ProgressView().controlSize(.large).padding(.top, 80)
            } else {
                ContentUnavailableView.search(text: model.query).padding(.top, 40)
            }
        }
        if !teams.isEmpty {
            VStack(spacing: 10) {
                SectionTitle("Teams")
                list(teams, remember: true)
            }
        }
        if !players.isEmpty {
            VStack(spacing: 10) {
                SectionTitle("Players")
                list(players, remember: true)
            }
        }
        if !coaches.isEmpty {
            VStack(spacing: 10) {
                SectionTitle("Coaches")
                list(coaches, remember: true)
            }
        }
        // ESPN's search is still looking for the ones the app does not know: retired players, old names.
        if model.searching, !model.results.isEmpty {
            ProgressView().padding(.top, 4)
        }
    }

    private func list(_ items: [SearchResult], remember: Bool) -> some View {
        Rows(items) { item in
            PaneLink(value: model.route(item)) {
                HStack(spacing: 12) {
                    switch item.kind {
                    case .team:
                        Logo(url: item.image, size: 34).frame(width: 40, height: 40)
                    case .player:
                        Headshot(url: item.image, size: 40)
                    case .coach:
                        // The search has no photo of a coach: his team's logo stands in.
                        Logo(url: model.teamRef(item.target)?.logo, size: 30)
                            .frame(width: 40, height: 40)
                            .background(.primary.opacity(0.06), in: .circle)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.name).font(.body.weight(.medium)).lineLimit(1)
                        if !item.subtitle.isEmpty {
                            Text(item.subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.right").font(.caption2.weight(.bold)).foregroundStyle(.tertiary)
                }
                .padding(.vertical, 8)
                .contentShape(.rect)
                // In the first of two panes, the result the second one shows is marked.
                .listRowMark(pane?.selected == model.route(item))
            }
            .buttonStyle(.plain)
            // A result that is opened goes to the top of the recent ones.
            .simultaneousGesture(TapGesture().onEnded { if remember { model.remember(item) } })
        }
        .modifier(InsetCard())
    }
}
