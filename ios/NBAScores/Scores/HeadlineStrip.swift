import NBAKit
import SwiftUI

/// The news of the league, side by side on top of today's scores. A tap opens one in the reader.
struct HeadlineStrip: View {
    let articles: [Article]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 5) {
                Image(systemName: "flame.fill").foregroundStyle(.orange)
                Text("Hot news")
            }
            .font(.subheadline.weight(.bold))
            .padding(.horizontal, Theme.margin + 4)
            ScrollView(.horizontal) {
                LazyHStack(spacing: 10) {
                    ForEach(articles) { article in
                        PaneLink(value: Route.article(article)) { HeadlineCard(article: article) }
                            .buttonStyle(.plain)
                    }
                }
                .scrollTargetLayout()
                .padding(.horizontal, Theme.margin)
            }
            .scrollIndicators(.hidden)
            .scrollTargetBehavior(.viewAligned)
        }
    }
}

/// One of the news: its picture, its title, and how long ago it came.
struct HeadlineCard: View {
    let article: Article
    @Environment(\.pane) private var pane

    var body: some View {
        HStack(spacing: 10) {
            Color.primary.opacity(0.06)
                .frame(width: 80, height: 80)
                .overlay {
                    if let image = article.image {
                        AsyncImage(url: image) { phase in
                            if let picture = phase.image { picture.resizable().scaledToFill() }
                        }
                    } else {
                        Image(systemName: "newspaper").font(.title3).foregroundStyle(.tertiary)
                    }
                }
                .clipShape(.rect(cornerRadius: 14))
            VStack(alignment: .leading, spacing: 4) {
                Text(article.title)
                    .font(.system(.footnote, design: .serif).weight(.semibold))
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .layoutPriority(1)
                Spacer(minLength: 0)
                HStack(spacing: 4) {
                    Text(article.source).fontWeight(.bold).foregroundStyle(.tint)
                    if let published = article.published { Text("· \(Ago.text(published))") }
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(.vertical, 2)
        }
        .padding(8)
        .frame(width: 276, height: 96)
        .background(Theme.card, in: .rect(cornerRadius: Theme.cardRadius))
        // In the first of two panes, the article the second one shows is marked.
        .overlay {
            if pane?.selected == .article(article) {
                RoundedRectangle(cornerRadius: Theme.cardRadius).strokeBorder(.tint, lineWidth: 2)
            }
        }
    }
}
