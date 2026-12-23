import SwiftUI

/// A page of the settings.
enum SettingsPage: String, Hashable {
    case sports, cache
}

/// The settings, which the choice of the sport opens: the sports followed, and what the app keeps on disk.
struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var path: [SettingsPage] = []
    @State private var cached: Int?

    var body: some View {
        NavigationStack(path: $path) {
            List {
                NavigationLink(value: SettingsPage.sports) {
                    row("Sports", symbol: "sportscourt.fill", color: model.sport.tint,
                        detail: "\(model.sports.count) of \(Sport.offered.count)")
                }
                NavigationLink(value: SettingsPage.cache) {
                    row("Cache", symbol: "internaldrive.fill", color: .gray,
                        detail: cached.map { CacheUsage.text($0) } ?? "")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .navigationDestination(for: SettingsPage.self) { page in
                switch page {
                case .sports: SportsPicker()
                case .cache: CacheView()
                }
            }
        }
        // Measured again on the way back from the cache's page, where it may have been cleared.
        .task(id: path) {
            cached = await CacheUsage.measure().reduce(0) { $0 + $1.bytes }
        }
        #if DEBUG
        .onAppear {
            if let page = UserDefaults.standard.string(forKey: "settings").flatMap(SettingsPage.init) { path = [page] }
        }
        #endif
    }

    private func row(_ title: String, symbol: String, color: Color, detail: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(color.gradient, in: .rect(cornerRadius: 7))
            Text(title)
            Spacer(minLength: 8)
            Text(detail).foregroundStyle(.secondary).monospacedDigit()
        }
    }
}
