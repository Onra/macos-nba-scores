import SwiftUI

/// The settings: the sports followed, the results kept hidden, and what the app keeps on disk.
struct TVSettings: View {
    @Environment(AppModel.self) private var model
    @State private var shares: [CacheShare]?
    @State private var confirming = false

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            HStack(alignment: .top, spacing: 80) {
                VStack(spacing: 24) {
                    Image(systemName: "sportscourt.fill").font(.system(size: 140)).foregroundStyle(.tint)
                    Text("Money Time").font(.title2.weight(.bold))
                    Text("Scores, standings, teams and players of the sports you follow.")
                        .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
                .frame(maxWidth: 620, maxHeight: .infinity)
                List {
                    Section("Sports") {
                        ForEach(Sport.offered) { sport in
                            Button { toggle(sport) } label: {
                                HStack(spacing: 20) {
                                    Image(systemName: sport.symbol).foregroundStyle(sport.tint).frame(width: 50)
                                    VStack(alignment: .leading) {
                                        Text(sport.name)
                                        Text(sport.game).font(.caption).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    if model.sports.contains(sport) { Image(systemName: "checkmark").fontWeight(.bold) }
                                }
                            }
                        }
                    }
                    Section {
                        Toggle("Hide the results", isOn: $model.noSpoilers)
                    } header: {
                        Text("Scores")
                    } footer: {
                        Text("The results of the last three days stay hidden until a game is opened.")
                    }
                    Section {
                        ForEach(shares ?? []) { share in
                            LabeledContent(share.name, value: CacheUsage.text(share.bytes))
                        }
                        Button("Clear the cache", role: .destructive) { confirming = true }
                            .disabled(shares?.isEmpty ?? true)
                    } header: {
                        Text("Cache · \(CacheUsage.text((shares ?? []).reduce(0) { $0 + $1.bytes }))")
                    } footer: {
                        Text("What the app has fetched is kept to open pages faster. Nothing is lost by clearing it.")
                    }
                }
                .frame(maxWidth: 900)
            }
            .confirmationDialog("Clear the cache?", isPresented: $confirming, titleVisibility: .visible) {
                Button("Clear the cache", role: .destructive) {
                    Task {
                        await CacheUsage.clear()
                        shares = await CacheUsage.measure()
                    }
                }
            }
            .task { shares = await CacheUsage.measure() }
        }
    }

    /// One sport at least stays followed.
    private func toggle(_ sport: Sport) {
        var picked = Set(model.sports)
        if picked.contains(sport) {
            guard picked.count > 1 else { return }
            picked.remove(sport)
        } else {
            picked.insert(sport)
        }
        model.follow(picked)
    }
}

/// The app's first question: which sports. Until it is answered there is nothing to show.
struct TVWelcome: View {
    @Environment(AppModel.self) private var model
    @State private var picked: Set<Sport> = []

    var body: some View {
        VStack(spacing: 40) {
            VStack(spacing: 10) {
                Text("Welcome to Money Time").font(.title.weight(.bold))
                Text("Which sports do you follow? Each has its own scores, standings and search.")
                    .font(.headline).foregroundStyle(.secondary)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(380), spacing: 40), count: 4), spacing: 40) {
                ForEach(Sport.offered) { sport in
                    Button {
                        if picked.contains(sport) { picked.remove(sport) } else { picked.insert(sport) }
                    } label: {
                        VStack(alignment: .leading, spacing: 0) {
                            HStack {
                                Image(systemName: sport.symbol).font(.title2).foregroundStyle(sport.tint)
                                Spacer()
                                Image(systemName: picked.contains(sport) ? "checkmark.circle.fill" : "circle")
                                    .font(.title3)
                                    .foregroundStyle(picked.contains(sport) ? AnyShapeStyle(.green) : AnyShapeStyle(.tertiary))
                            }
                            Spacer(minLength: 0)
                            Text(sport.name).font(.headline)
                            Text(sport.game).font(.caption).foregroundStyle(.secondary)
                        }
                        .padding(26)
                        .frame(width: 380, height: 210, alignment: .topLeading)
                    }
                    .buttonStyle(.card)
                }
            }
            Button("Continue") { model.follow(picked) }
                .disabled(picked.isEmpty)
        }
    }
}
