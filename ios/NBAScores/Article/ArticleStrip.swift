import NBAKit
import SwiftUI

/// The articles that go with a game, side by side: the game's own first. A tap opens one in the reader.
struct ArticleStrip: View {
    let articles: [Article]
    /// The two teams of the game, whose logos stand in for an article without a picture.
    var teams: [Team] = []

    var body: some View {
        VStack(spacing: 10) {
            SectionTitle("Read").padding(.horizontal, Theme.margin)
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: 12) {
                    ForEach(articles) { article in
                        NavigationLink(value: Route.article(article)) { ArticleCard(article: article, teams: teams) }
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

/// One article of the strip: its picture, where it comes from, its title.
struct ArticleCard: View {
    let article: Article
    var teams: [Team] = []
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.primary.opacity(0.06)
                .frame(height: 132)
                .overlay {
                    if let image = article.image {
                        AsyncImage(url: image) { phase in
                            if let picture = phase.image { picture.resizable().scaledToFill() }
                        }
                    } else if teams.count == 2 {
                        HStack(spacing: 18) {
                            Logo(teams[0], size: 60)
                            Text("@").font(.title3.weight(.semibold)).foregroundStyle(.tertiary)
                            Logo(teams[1], size: 60)
                        }
                    } else {
                        Image(systemName: "newspaper").font(.title).foregroundStyle(.tertiary)
                    }
                }
                .clipped()
            VStack(alignment: .leading, spacing: 6) {
                ArticleSource(article: article)
                Text(article.title)
                    .font(.system(.subheadline, design: .serif).weight(.semibold))
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(12)
            .frame(height: 104, alignment: .top)
        }
        .frame(width: 264)
        .background(Theme.card)
        .clipShape(.rect(cornerRadius: Theme.cardRadius))
    }
}

/// Where an article comes from and when: "ESPN · Recap · 5h ago", with the logo of the team it is about.
struct ArticleSource: View {
    let article: Article
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 5) {
            if let logo = model.teams[article.teamID]?.logo { Logo(url: logo, size: 16) }
            Text(article.source).fontWeight(.bold).foregroundStyle(.tint)
            if !article.kind.isEmpty { Text("· \(article.kind)") }
            if let published = article.published { Text("· \(Ago.text(published))") }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .lineLimit(1)
    }
}

enum Ago {
    /// "12m ago", "5h ago", "2d ago", then the day.
    static func text(_ date: Date, now: Date = Date()) -> String {
        let seconds = now.timeIntervalSince(date)
        if seconds < 3600 { return "\(max(Int(seconds / 60), 1))m ago" }
        if seconds < 86400 { return "\(Int(seconds / 3600))h ago" }
        if seconds < 7 * 86400 { return "\(Int(seconds / 86400))d ago" }
        return date.formatted(.dateTime.day().month(.abbreviated))
    }
}
