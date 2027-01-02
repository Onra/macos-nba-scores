import Charts
import SwiftUI

/// What the app keeps on disk: how much, of which sport, and a way to clear it.
struct CacheView: View {
    @State private var shares: [CacheShare]?
    @State private var confirming = false

    private var total: Int { (shares ?? []).reduce(0) { $0 + $1.bytes } }

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(shares == nil ? " " : CacheUsage.text(total))
                            .font(.system(.largeTitle, design: .rounded).weight(.bold))
                            .contentTransition(.numericText())
                        Text("kept on this device").font(.subheadline).foregroundStyle(.secondary)
                    }
                    if let shares, !shares.isEmpty { bar(shares) }
                }
                .padding(.vertical, 6)
            } footer: {
                Text("What the app has already fetched is kept to open pages faster and to spare the network. Nothing is lost by clearing it: it is fetched again when it is needed.")
            }
            if let shares, !shares.isEmpty {
                Section {
                    ForEach(shares) { share in
                        HStack(spacing: 12) {
                            Circle().fill(share.color).frame(width: 10, height: 10)
                            Label(share.name, systemImage: share.symbol)
                                .labelStyle(.titleOnly)
                            Spacer(minLength: 8)
                            Text(CacheUsage.text(share.bytes)).foregroundStyle(.secondary).monospacedDigit()
                        }
                        #if os(tvOS)
                        .focusable()
                        .contextMenu {
                            Button("Clear", role: .destructive) { clear(share) }
                        }
                        #else
                        .swipeActions {
                            Button("Clear", role: .destructive) { clear(share) }
                        }
                        #endif
                    }
                } footer: {
                    #if os(tvOS)
                    Text("Hold the remote's centre on a line to clear only that part.")
                    #else
                    Text("Swipe a line to clear only that part.")
                    #endif
                }
                Section {
                    Button("Clear the cache", systemImage: "trash", role: .destructive) { confirming = true }
                        .tint(.red)
                        .confirmationDialog("Clear \(CacheUsage.text(total)) of cache?", isPresented: $confirming, titleVisibility: .visible) {
                            Button("Clear the cache", role: .destructive) { clear(nil) }
                        }
                }
            }
        }
        .navigationTitle("Cache")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            #if DEBUG
            if UserDefaults.standard.bool(forKey: "clearCache") { await CacheUsage.clear() }
            #endif
            shares = await CacheUsage.measure()
        }
    }

    /// One bar for the whole cache, each part in the colour of its sport.
    private func bar(_ shares: [CacheShare]) -> some View {
        Chart(shares) { share in
            BarMark(x: .value("Size", share.bytes))
                .foregroundStyle(share.color)
                .accessibilityLabel(share.name)
                .accessibilityValue(CacheUsage.text(share.bytes))
        }
        .chartXScale(domain: 0...max(total, 1))
        .chartXAxis(.hidden)
        .chartLegend(.hidden)
        .frame(height: 22)
        .clipShape(.rect(cornerRadius: 6))
    }

    private func clear(_ share: CacheShare?) {
        Task {
            await CacheUsage.clear(share)
            let measured = await CacheUsage.measure()
            withAnimation { shares = measured }
        }
    }
}
