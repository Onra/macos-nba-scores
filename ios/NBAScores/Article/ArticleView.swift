import NBAKit
import SwiftUI

/// An article, set for reading: its picture, its title, and its text in a serif face with room to breathe.
/// The players and teams it links to open in the app; any other link opens in a Safari sheet.
struct ArticleView: View {
    let article: Article
    @Environment(AppModel.self) private var model
    /// The article with its text, once it is had.
    @State private var full: Article?
    @State private var blocks: [ArticleBlock] = []
    @State private var failed = false
    @State private var settingStyle = false
    @AppStorage("readerFont") private var face = ReaderFont.charter
    @AppStorage("readerSize") private var size = ReaderStyle.defaultSize

    private var style: ReaderStyle { ReaderStyle(face: face, size: size) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                hero
                VStack(alignment: .leading, spacing: 14) {
                    header
                    if !blocks.isEmpty {
                        text
                        footer
                    } else if failed {
                        ContentUnavailableView {
                            Label("Couldn't load the article", systemImage: "wifi.slash")
                        } actions: {
                            Button("Try again") { Task { await load() } }.buttonStyle(.pill)
                            if let link = article.link {
                                Button("Read it on \(article.source)") { model.web = WebPage(url: link) }
                            }
                        }
                    } else {
                        ProgressView().controlSize(.large).frame(maxWidth: .infinity, minHeight: 200)
                    }
                }
                .padding(.horizontal, 22)
                .padding(.top, 18)
                .padding(.bottom, 40)
            }
        }
        .background(Theme.paper)
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        #if !os(tvOS)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { settingStyle = true } label: { Image(systemName: "textformat.size") }
                    .accessibilityLabel("Text settings")
                    .popover(isPresented: $settingStyle) {
                        ReaderSettings().presentationCompactAdaptation(.popover)
                    }
            }
            if let link = article.link {
                ToolbarSpacer(.fixed, placement: .topBarTrailing)
                ToolbarItem(placement: .topBarTrailing) {
                    ShareLink(item: link) { Image(systemName: "square.and.arrow.up") }
                }
                ToolbarSpacer(.fixed, placement: .topBarTrailing)
                ToolbarItem(placement: .topBarTrailing) {
                    Button { model.web = WebPage(url: link) } label: { Image(systemName: "safari") }
                        .accessibilityLabel("Open on \(article.source)")
                }
            }
        }
        #endif
        .environment(\.openURL, OpenURLAction { url in
            open(url)
            return .handled
        })
        .task(id: article.id) { await load() }
    }

    private func load() async {
        failed = false
        guard let loaded = await model.story(article), let body = loaded.body else {
            failed = true
            return
        }
        var parsed = ArticleHTML.blocks(body)
        // The picture that opens the text is already on top of the page.
        if case .image(let url, _)? = parsed.first, article.image.map({ News.samePicture(url, $0) }) ?? true { parsed.removeFirst() }
        full = loaded
        blocks = parsed
        failed = parsed.isEmpty
    }

    /// ESPN's links to a player or a team open their page here; the rest opens in a Safari sheet.
    private func open(_ url: URL) {
        let path = url.path
        if url.host()?.hasSuffix("espn.com") == true {
            if let id = path.firstMatch(of: /\/nba\/player\/(?:[a-z]+\/)?_\/id\/(\d+)/).map({ String($0.1) }) {
                model.push(.player(id))
                return
            }
            if let abbr = path.firstMatch(of: /\/nba\/team\/(?:[a-z]+\/)?_\/name\/([a-z]+)/).map({ String($0.1) }),
               let team = model.team(abbr: abbr) {
                model.push(.team(team.id, 0))
                return
            }
        }
        if url.host()?.hasSuffix("espn.com") == true {
            // The other leagues' links are written the same way, under the league's name.
            for (name, store) in [("nfl", model.nfl as LeagueStore), ("mlb", model.mlb as LeagueStore), ("nhl", model.nhl as LeagueStore), ("college-football", model.cfb as LeagueStore), ("mens-college-basketball", model.cbb as LeagueStore), ("wnba", model.wnba as LeagueStore)] where path.hasPrefix("/\(name)/") {
                if let id = path.firstMatch(of: /\/player\/(?:[a-z]+\/)?_\/id\/(\d+)/).map({ String($0.1) }) {
                    model.push(store.route(player: id))
                    return
                }
                if let abbr = path.firstMatch(of: /\/team\/(?:[a-z]+\/)?_\/name\/([a-z]+)/).map({ String($0.1) }),
                   let team = store.teamList.first(where: { $0.abbr.lowercased() == abbr }) {
                    model.push(store.route(team: team.id))
                    return
                }
                if let id = path.firstMatch(of: /\/game\/_\/gameId\/(\d+)/).map({ String($0.1) }) {
                    model.push(store.route(game: id))
                    return
                }
            }
        }
        model.web = WebPage(url: url)
    }

    // MARK: Parts

    @ViewBuilder private var hero: some View {
        if let image = article.image {
            Color.primary.opacity(0.06)
                .aspectRatio(16 / 9, contentMode: .fit)
                .overlay {
                    AsyncImage(url: image) { phase in
                        if let picture = phase.image { picture.resizable().scaledToFill() }
                    }
                }
                .clipped()
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            ArticleSource(article: article)
            Text(article.title)
                .font(style.title)
                .bold()
                .lineSpacing(style.size * 0.1)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 6) {
                if !article.byline.isEmpty { Text(article.byline) }
                if !article.byline.isEmpty, !blocks.isEmpty { Text("·") }
                if !blocks.isEmpty { Text("\(ArticleHTML.minutes(blocks)) min read") }
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
            Divider().padding(.top, 4)
        }
    }

    private var text: some View {
        let style = style
        return VStack(alignment: .leading, spacing: style.paragraphSpacing) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                switch block {
                case .heading(let spans):
                    Text(attributed(spans))
                        .font(style.heading)
                        .bold()
                        .padding(.top, style.size * 0.4)
                case .paragraph(let spans):
                    Text(attributed(spans)).lineSpacing(style.lineSpacing)
                case .quote(let spans):
                    Text(attributed(spans))
                        .italic()
                        .lineSpacing(style.lineSpacing)
                        .foregroundStyle(.secondary)
                        .padding(.leading, 16)
                        .overlay(alignment: .leading) { Capsule().fill(.tint).frame(width: 3) }
                case .item(let spans):
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text("•").foregroundStyle(.tint)
                        Text(attributed(spans)).lineSpacing(style.lineSpacing)
                    }
                case .image(let url, let caption):
                    VStack(alignment: .leading, spacing: 6) {
                        AsyncImage(url: url) { phase in
                            if let picture = phase.image {
                                picture.resizable().scaledToFit().clipShape(.rect(cornerRadius: 12))
                            } else {
                                Color.primary.opacity(0.06).aspectRatio(16 / 9, contentMode: .fit).clipShape(.rect(cornerRadius: 12))
                            }
                        }
                        if !caption.isEmpty {
                            Text(caption).font(style.caption).foregroundStyle(.secondary).lineLimit(5)
                        }
                    }
                case .video(let poster, let link):
                    ArticleVideo(poster: poster, link: link)
                case .embed(let html, let height):
                    ArticleEmbed(html: html, declared: height, open: open).padding(.horizontal, -ArticleEmbed.bleed)
                case .rule:
                    Divider().padding(.vertical, 4)
                }
            }
        }
        .font(style.body)
        .tint(.accentColor)
        #if !os(tvOS)
        .textSelection(.enabled)
        #endif
        .animation(.snappy, value: size)
    }

    /// Where the article comes from, and the way to it.
    @ViewBuilder private var footer: some View {
        if let link = article.link {
            VStack(alignment: .leading, spacing: 12) {
                Divider()
                Button { model.web = WebPage(url: link) } label: {
                    Label("Read it on \(article.source)", systemImage: "safari").font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.pill)
            }
            .padding(.top, 10)
        }
    }

    private func attributed(_ spans: [ArticleSpan]) -> AttributedString {
        var text = AttributedString()
        for span in spans {
            var piece = AttributedString(span.text)
            var intent: InlinePresentationIntent = []
            if span.bold { intent.insert(.stronglyEmphasized) }
            if span.italic { intent.insert(.emphasized) }
            if !intent.isEmpty { piece.inlinePresentationIntent = intent }
            if let link = span.link { piece.link = link }
            text += piece
        }
        return text
    }
}
