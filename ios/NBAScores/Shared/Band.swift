import NBAKit
import SwiftUI

/// The top of a team's or a player's page: a band in the team's colour, its text in white.
struct Band<Content: View>: View {
    let colors: TeamColors
    @ViewBuilder var content: Content

    var body: some View {
        content
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                LinearGradient(colors: [colors.band, colors.band.mix(with: .black, by: 0.28)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            }
            .clipShape(.rect(cornerRadius: 26))
    }
}

/// The star of a page's toolbar: keeps a team or a player among the favourites.
struct FavoriteButton: View {
    let item: SearchResult
    @Environment(AppModel.self) private var model

    var body: some View {
        let on = item.kind == .team ? model.isFavorite(team: item.target) : model.isFavorite(player: item.target)
        Button { model.toggleFavorite(item) } label: {
            Image(systemName: on ? "star.fill" : "star")
                .foregroundStyle(on ? .yellow : .primary)
                .symbolEffect(.bounce, value: on)
        }
        .sensoryFeedback(.impact(weight: .light), trigger: on)
        .accessibilityLabel(on ? "Remove from favourites" : "Add to favourites")
    }
}

/// A line of a card: a label on the left, what it is on the right.
struct FactRow: View {
    let label: String
    let value: String
    var color: Color?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(label).foregroundStyle(.secondary)
            Spacer(minLength: 8)
            Text(value).monospacedDigit().multilineTextAlignment(.trailing).foregroundStyle(color ?? .primary)
        }
        .font(.subheadline)
        .padding(.vertical, 9)
    }
}

/// Rows of a card, with a rule between them.
struct Rows<Data: RandomAccessCollection, Row: View>: View where Data.Element: Identifiable {
    let data: Data
    @ViewBuilder let row: (Data.Element) -> Row

    init(_ data: Data, @ViewBuilder row: @escaping (Data.Element) -> Row) {
        self.data = data
        self.row = row
    }

    var body: some View {
        VStack(spacing: 0) {
            ForEach(data) { item in
                row(item)
                if item.id != data.last?.id { Divider() }
            }
        }
    }
}
