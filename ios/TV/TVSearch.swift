import NBAKit
import SwiftUI

/// The search of tvOS: the keyboard at the top, the sports under it, and what is found in a grid.
/// Before a word is typed: the favourites and the recent searches of the sport.
struct TVSearch: View {
    @Environment(AppModel.self) private var model

    private let columns = Array(repeating: GridItem(.fixed(280), spacing: TVLayout.gap), count: 5)

    var body: some View {
        @Bindable var model = model
        let typed = model.query.trimmingCharacters(in: .whitespaces).count >= 2
        NavigationStack {
            TVPage {
                if typed {
                    if model.results.isEmpty {
                        if model.searching {
                            ProgressView().frame(maxWidth: .infinity, minHeight: 300)
                        } else {
                            ContentUnavailableView.search(text: model.query)
                        }
                    } else {
                        grid(model.results, remember: true)
                    }
                } else if model.favorites.isEmpty, model.recents.isEmpty {
                    ContentUnavailableView("Players and teams", systemImage: "magnifyingglass",
                                           description: Text("Star a team or a player to keep it here."))
                } else {
                    if !model.favorites.isEmpty {
                        TVShelf("Favourites") { ForEach(model.favorites) { TVPersonCard(result: $0) } }
                    }
                    if !model.recents.isEmpty {
                        TVShelf(title: "Recent") {
                            Button("Clear") { model.clearRecents() }
                        } content: {
                            ForEach(model.recents) { TVPersonCard(result: $0) }
                        }
                    }
                }
            }
            .searchable(text: $model.query, prompt: model.sport == .nba ? "Players, teams and coaches" : "Players and teams")
            .searchScopes(Binding(get: { model.sport }, set: { model.show($0) })) {
                ForEach(model.sports) { Text($0.short).tag($0) }
            }
            .navigationDestination(for: Route.self) { TVRouteView(route: $0, sport: model.sport) }
            .task(id: model.sport) { await model.fetchPlayerIndex() }
        }
    }

    private func grid(_ results: [SearchResult], remember: Bool) -> some View {
        LazyVGrid(columns: columns, alignment: .leading, spacing: 50) {
            ForEach(results) { TVPersonCard(result: $0, remember: remember) }
        }
        .tvMargins()
        .padding(.top, 20)
    }
}
