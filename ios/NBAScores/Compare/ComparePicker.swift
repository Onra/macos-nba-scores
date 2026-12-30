import NBAKit
import SwiftUI

/// The button of a player's page that sets him beside another player of his sport: it asks which one,
/// then opens the comparison after the page.
struct CompareButton: View {
    let sport: Sport
    let id: String
    let name: String
    @State private var picking = false
    @Environment(AppModel.self) private var model

    var body: some View {
        Button { picking = true } label: { Image(systemName: "person.line.dotted.person.fill") }
            .accessibilityLabel("Compare")
            .sheet(isPresented: $picking) {
                ComparePicker(sport: sport, me: id, name: name) { result in
                    picking = false
                    model.push(.compare(CompareKey(sport: sport, a: id, b: result.target)))
                }
                .sheetRoom()
            }
    }
}

/// Picks the player to compare with: the search of the sport, players only. Before a word is typed, the
/// players kept and those lately searched.
struct ComparePicker: View {
    let sport: Sport
    /// The player being compared, who is not offered.
    let me: String
    let name: String
    let pick: (SearchResult) -> Void
    @State private var query = ""
    @State private var results: [SearchResult] = []
    @State private var searching = false
    @FocusState private var focused: Bool
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let typed = query.trimmingCharacters(in: .whitespaces).count >= 2
        let known = model.knownPlayers(sport).filter { $0.target != me }
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    field
                    if typed {
                        if !results.isEmpty {
                            list(results)
                        } else if searching {
                            ProgressView().controlSize(.large).padding(.top, 60)
                        } else {
                            ContentUnavailableView.search(text: query).padding(.top, 20)
                        }
                    } else if known.isEmpty {
                        ContentUnavailableView {
                            Label("Search a player", systemImage: "person.line.dotted.person.fill")
                        } description: {
                            Text(name.isEmpty ? "Any \(sport.name) player." : "Any \(sport.name) player, to set beside \(name).")
                        }
                        .padding(.top, 30)
                    } else {
                        VStack(spacing: 10) {
                            SectionTitle("Favourites and recent")
                            list(known)
                        }
                    }
                }
                .padding(.horizontal, Theme.margin)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.immediately)
            .background(Theme.page)
            .navigationTitle("Compare with")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
        }
        .tint(sport.tint)
        .autocorrectionDisabled()
        .onAppear { focused = true }
        // The search waits for 0.3 s without a key, as the search tab does.
        .task(id: query) {
            guard typed else {
                results = []
                searching = false
                return
            }
            searching = true
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            let found = await model.findPlayers(query, sport: sport).filter { $0.target != me }
            guard !Task.isCancelled else { return }
            results = found
            searching = false
        }
    }

    private var field: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("\(sport.name) players", text: $query)
                .textFieldStyle(.plain)
                .focused($focused)
                .submitLabel(.search)
            if !query.isEmpty {
                Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(Theme.card, in: .capsule)
    }

    private func list(_ items: [SearchResult]) -> some View {
        Rows(items) { item in
            Button { pick(item) } label: {
                HStack(spacing: 12) {
                    Headshot(url: item.image, size: 40)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.name).font(.body.weight(.medium)).lineLimit(1)
                        if !item.subtitle.isEmpty {
                            Text(item.subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                    Spacer(minLength: 4)
                }
                .padding(.vertical, 8)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
        .modifier(InsetCard())
    }
}
