import Foundation

/// An article about a game or a team.
public struct Article: Codable, Hashable, Sendable, Identifiable {
    /// The source's own id, with the source before it: "espn:50776378".
    public var id = ""
    /// "ESPN", "CelticsBlog"
    public var source = ""
    /// "Preview", "Recap", or empty for any other article.
    public var kind = ""
    public var title = ""
    public var summary = ""
    public var byline = ""
    public var published: Date?
    public var image: URL?
    /// The article on its site.
    public var link: URL?
    /// Where its text is to be had, when it did not come with the article.
    public var content: URL?
    /// Its text, as HTML.
    public var body: String?
    /// ESPN's id of the team whose news it came with; empty for a game's own article.
    public var teamID = ""

    public init() {}
}

public enum News {
    /// The blog of a team on SB Nation, by ESPN abbreviation: its name and its site. Their feeds have the
    /// whole text of each article. Not every team has one that is still written.
    public static let blogs: [String: (name: String, site: String)] = [
        "ATL": ("Peachtree Hoops", "www.peachtreehoops.com"), "BOS": ("CelticsBlog", "www.celticsblog.com"),
        "BKN": ("NetsDaily", "www.netsdaily.com"), "CLE": ("Fear the Sword", "www.fearthesword.com"),
        "DAL": ("Mavs Moneyball", "www.mavsmoneyball.com"), "DET": ("Detroit Bad Boys", "www.detroitbadboys.com"),
        "GS": ("Golden State of Mind", "www.goldenstateofmind.com"), "HOU": ("The Dream Shake", "www.thedreamshake.com"),
        "LAL": ("Silver Screen and Roll", "www.silverscreenandroll.com"), "MIL": ("Brew Hoop", "www.brewhoop.com"),
        "MIN": ("Canis Hoopus", "www.canishoopus.com"), "NY": ("Posting and Toasting", "www.postingandtoasting.com"),
        "PHI": ("Liberty Ballers", "www.libertyballers.com"), "PHX": ("Bright Side of the Sun", "www.brightsideofthesun.com"),
        "POR": ("Blazer's Edge", "www.blazersedge.com"), "SA": ("Pounding the Rock", "www.poundingtherock.com"),
        "TOR": ("Raptors HQ", "www.raptorshq.com"), "UTAH": ("SLC Dunk", "www.slcdunk.com"),
        "WSH": ("Bullets Forever", "www.bulletsforever.com"),
    ]

    public static func blogFeed(_ abbr: String) -> URL? {
        blogs[abbr].flatMap { URL(string: "https://\($0.site)/rss/index.xml") }
    }

    /// One article of ESPN's, as its news lists and a game's summary have it. nil for what is not to be read:
    /// a video, a subscribers' article.
    public static func espn(_ json: JSON, teamID: String = "") -> Article? {
        let type = json["type"].text
        guard json["id"].exists, type != "Media", json["premium"].bool != true else { return nil }
        var article = Article()
        article.id = "espn:\(json["id"].text)"
        article.source = "ESPN"
        article.kind = type == "Preview" || type == "Recap" ? type : ""
        article.title = json["headline"].string ?? json["title"].text
        article.summary = json["description"].text
        article.byline = json["byline"].string ?? json["source"].text
        article.published = Game.parseDate(json["published"].text)
        article.image = URL(string: json["images"][0]["url"].text)
        article.link = URL(string: json["links"]["web"]["href"].text)
        article.content = URL(string: json["links"]["api"]["self"]["href"].text)
        article.body = story(json)
        article.teamID = teamID
        return article.title.isEmpty ? nil : article
    }

    /// The articles of one of ESPN's news lists.
    public static func espnList(_ json: JSON, teamID: String) -> [Article] {
        json["articles"].array.compactMap { espn($0, teamID: teamID) }
    }

    /// The news of the league, from ESPN's list of them: the stories and the headlines, without the
    /// previews and recaps written by machine for every game, which go with their game.
    public static func headlines(_ json: JSON, limit: Int = 10) -> [Article] {
        Array(espnList(json, teamID: "").filter { $0.kind.isEmpty }.prefix(limit))
    }

    /// The text of an article, from ESPN's answer for it.
    public static func espnStory(_ json: JSON) -> String? {
        story(json["headlines"][0])
    }

    /// Where an article's text is to be had with its graphics: ESPN leaves them out unless asked.
    public static func storyURL(_ url: URL) -> URL {
        guard var parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return url }
        var items = parts.queryItems ?? []
        guard !items.contains(where: { $0.name == "enable" }) else { return url }
        items.append(URLQueryItem(name: "enable", value: "inlines"))
        parts.queryItems = items
        return parts.url ?? url
    }

    /// An article's text with what ESPN keeps beside it put back in. The text only marks the place of a
    /// photo ("<photo2>", the second of the article's pictures) or of a graphic ("<inline1>", the first of
    /// its inlines): here each mark becomes HTML that `ArticleHTML` reads.
    static func story(_ json: JSON) -> String? {
        guard let story = json["story"].string else { return nil }
        guard story.contains("<photo") || story.contains("<inline") else { return story }
        let photos = json["images"].array.filter { $0["type"].text != "Media" }
        let inlines = json["inlines"].array
        return story.replacing(/<(photo|inline)(\d+)[^>]*>/) { match in
            let list = match.1 == "photo" ? photos : inlines
            guard let number = Int(match.2), number > 0, number <= list.count else { return "" }
            return match.1 == "photo" ? photo(list[number - 1]) : inline(list[number - 1])
        }
    }

    /// A photo of an article, with its caption and whose it is.
    static func photo(_ json: JSON) -> String {
        guard var url = json["url"].string, !url.isEmpty else { return "" }
        // The largest ones are several megabytes: ESPN's own resizer makes them fit a phone.
        if (json["width"].int ?? 0) > 1296, let path = URL(string: url)?.path, url.contains("a.espncdn.com/photo/") {
            url = "https://a.espncdn.com/combiner/i?img=\(path)&w=1080"
        }
        let caption = [json["caption"].text, json["credit"].text].filter { !$0.isEmpty }.joined(separator: " ")
        return "<figure><img src=\"\(attribute(url))\"><figcaption>\(caption)</figcaption></figure>"
    }

    /// A graphic set in an article: a chart, a table, a video, a post from elsewhere. The boxes that send
    /// the reader to other pages of ESPN's are left out.
    static func inline(_ json: JSON) -> String {
        switch (json["type"].text, json["moduleType"].text) {
        case ("iFrame", _): embed(json["body"].text, height: json["height"].int ?? 0)
        case ("Module", "table"): table(json)
        default: ""
        }
    }

    static func embed(_ body: String, height: Int) -> String {
        // A video of YouTube's: its still, and the way to it.
        if let id = body.firstMatch(of: /youtube(?:-nocookie)?\.com\/embed\/([A-Za-z0-9_-]{6,})/)?.1 {
            return "<x-video href=\"https://www.youtube.com/watch?v=\(id)\" poster=\"https://i.ytimg.com/vi/\(id)/hqdefault.jpg\">"
        }
        // A chart of Datawrapper's is also published as a picture.
        if let id = body.firstMatch(of: /datawrapper\.dwcdn\.net\/([A-Za-z0-9]+)\//)?.1 {
            return "<figure><img src=\"https://datawrapper.dwcdn.net/\(id)/full.png\"></figure>"
        }
        // A post is written out in full in its quote: the script only dresses it.
        if body.contains("twitter-tweet") { return body }
        guard !body.isEmpty else { return "" }
        return "<x-embed height=\"\(height)\" html=\"\(Data(body.utf8).base64EncodedString())\">"
    }

    /// One of ESPN's tables, as a table of the web's.
    static func table(_ json: JSON) -> String {
        func row(_ cells: [JSON], _ tag: String) -> String {
            "<tr>" + cells.map { "<\(tag)>\($0.text)</\(tag)>" }.joined() + "</tr>"
        }
        let rows = json["json"]["body"].array.map { row($0.array, "td") }
        guard !rows.isEmpty else { return "" }
        let header = json["json"]["header"].array
        var html = json["headline"].text.isEmpty ? "" : "<h4>\(json["headline"].text)</h4>"
        html += "<div class=\"scroll\"><table>"
        if !header.isEmpty { html += "<thead>\(row(header, "th"))</thead>" }
        html += "<tbody>\(rows.joined())</tbody></table></div>"
        return "<x-embed height=\"0\" html=\"\(Data(html.utf8).base64EncodedString())\">"
    }

    /// A value as an attribute between double quotes holds it.
    static func attribute(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;")
    }

    /// Whether two addresses are those of one picture: ESPN serves each of its photos in several sizes,
    /// "r1760211_600x400_3-2.jpg" and "r1760211_1296x729_16-9.jpg".
    public static func samePicture(_ a: URL, _ b: URL) -> Bool {
        if a == b { return true }
        func stem(_ url: URL) -> Substring? { url.absoluteString.firstMatch(of: /\/(r\d+)_/)?.1 }
        guard let one = stem(a), let other = stem(b) else { return false }
        return one == other
    }

    /// The articles of an Atom feed, as SB Nation's blogs publish theirs: the whole text comes with each.
    public static func atom(_ xml: String, source: String, teamID: String) -> [Article] {
        xml.matches(of: /<entry>(.*?)<\/entry>/.dotMatchesNewlines()).compactMap { match in
            let entry = match.1
            func field(_ name: String) -> String {
                guard let found = entry.firstMatch(of: try! Regex("<\(name)[^>]*>(.*?)</\(name)>").dotMatchesNewlines()),
                      let text = found.output[1].substring else { return "" }
                return cdata(String(text))
            }
            var article = Article()
            article.source = source
            article.title = ArticleHTML.plain(field("title"))
            article.link = entry.firstMatch(of: /<link[^>]*rel="alternate"[^>]*href="([^"]+)"/).flatMap { URL(string: String($0.1)) }
            article.id = "\(source):\(field("id").isEmpty ? article.link?.absoluteString ?? article.title : field("id"))"
            article.byline = ArticleHTML.plain(field("name"))
            article.published = Game.parseDate(field("published"))
            article.summary = ArticleHTML.plain(field("summary")).replacingOccurrences(of: " […]", with: "…")
            let body = field("content")
            article.body = body.isEmpty ? nil : body
            article.image = body.firstMatch(of: /<img[^>]*\ssrc="([^"]+)"/).flatMap { URL(string: ArticleHTML.decode(String($0.1))) }
            article.teamID = teamID
            return article.title.isEmpty ? nil : article
        }
    }

    /// What a field of a feed holds: the inside of its CDATA block, or its text with the entities undone.
    static func cdata(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("<![CDATA["), trimmed.hasSuffix("]]>") {
            return String(trimmed.dropFirst(9).dropLast(3)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return ArticleHTML.decode(trimmed)
    }

    /// The articles to show with a game: the game's own first (ESPN's preview or recap), then those of the
    /// days around it, the ones that name the other team first, the latest first. An article that both
    /// teams' news have comes once.
    public static func forGame(own: Article?, others: [Article], tipoff: Date?, nicknames: [String: String],
                               days: Double = 3) -> [Article] {
        var seen: Set<String> = own.map { [$0.id] } ?? []
        let window = tipoff.map { $0.addingTimeInterval(-days * 86400)...$0.addingTimeInterval(days * 86400) }
        let kept = others.filter { article in
            guard seen.insert(article.id).inserted else { return false }
            guard let window else { return true }
            return article.published.map(window.contains) ?? false
        }
        /// An article of one team's news that names the other team is about their game, or near enough.
        func both(_ article: Article) -> Bool {
            nicknames.contains { id, nick in id != article.teamID && !nick.isEmpty && article.title.localizedCaseInsensitiveContains(nick) }
        }
        let sorted = kept.sorted {
            let (a, b) = (both($0), both($1))
            return a != b ? a : ($0.published ?? .distantPast) > ($1.published ?? .distantPast)
        }
        return (own.map { [$0] } ?? []) + sorted
    }
}

// MARK: Reading

/// A run of an article's text, with how it is to be set.
public struct ArticleSpan: Hashable, Sendable {
    public var text = ""
    public var bold = false
    public var italic = false
    public var link: URL?
}

/// A piece of an article, in the order they are read.
public enum ArticleBlock: Hashable, Sendable {
    case heading([ArticleSpan])
    case paragraph([ArticleSpan])
    case quote([ArticleSpan])
    /// An item of a list.
    case item([ArticleSpan])
    /// A picture and its caption.
    case image(URL, String)
    /// A video that plays elsewhere: its still and the way to it.
    case video(poster: URL, link: URL)
    /// A graphic of the web's own, a chart or a table: its HTML, to be shown as a browser would, and the
    /// height its source gives it, 0 when it gives none.
    case embed(html: String, height: Int)
    case rule

    /// The text of the block, for counting words.
    public var text: String {
        switch self {
        case .heading(let spans), .paragraph(let spans), .quote(let spans), .item(let spans): spans.map(\.text).joined()
        case .image, .video, .embed, .rule: ""
        }
    }
}

/// Turns the HTML of an article into what a reader shows: headings, paragraphs, quotes, lists and pictures.
/// It keeps the words and how they are stressed, and drops the rest: scripts, embeds, the tags ESPN and the
/// blogs use for their own page furniture.
public enum ArticleHTML {
    static let skipped: Set<String> = ["script", "style", "iframe", "noscript", "svg", "form", "button", "aside", "video", "table"]
    static let blocks: Set<String> = ["p", "div", "h1", "h2", "h3", "h4", "h5", "h6", "blockquote", "li", "ul", "ol", "figure", "section", "article"]

    public static func blocks(_ html: String) -> [ArticleBlock] {
        var builder = Builder()
        var rest = Substring(html)
        while let open = rest.firstIndex(of: "<") {
            builder.text(rest[..<open])
            guard let close = rest[open...].firstIndex(of: ">") else {
                rest = rest[rest.endIndex...]
                break
            }
            // "<!-- ... -->" may hold a ">".
            if rest[open...].hasPrefix("<!--"), let end = rest[open...].range(of: "-->") {
                rest = rest[end.upperBound...]
                continue
            }
            builder.tag(rest[rest.index(after: open)..<close])
            rest = rest[rest.index(after: close)...]
        }
        builder.text(rest)
        builder.flush()
        return builder.result
    }

    /// The minutes an article takes to read, at 230 words a minute.
    public static func minutes(_ blocks: [ArticleBlock]) -> Int {
        let words = blocks.reduce(0) { $0 + $1.text.split(whereSeparator: \.isWhitespace).count }
        return max(1, Int((Double(words) / 230).rounded()))
    }

    /// Text without its tags, entities and extra spaces: a title, a summary.
    public static func plain(_ html: String) -> String {
        decode(html.replacing(/<[^>]+>/, with: "")).split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    static let entities: [String: String] = [
        "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": " ", "mdash": "—", "ndash": "–",
        "rsquo": "’", "lsquo": "‘", "rdquo": "”", "ldquo": "“", "hellip": "…", "eacute": "é", "egrave": "è",
        "aacute": "á", "iacute": "í", "oacute": "ó", "uacute": "ú", "ntilde": "ñ", "ccedil": "ç", "uuml": "ü",
        "ouml": "ö", "auml": "ä", "scaron": "š", "ccaron": "č", "cacute": "ć", "deg": "°", "frac12": "½",
        "times": "×", "copy": "©", "reg": "®", "trade": "™", "bull": "•", "middot": "·",
    ]

    /// "&amp;", "&#8217;", "&#x2019;" -> the characters they stand for.
    public static func decode(_ text: String) -> String {
        guard text.contains("&") else { return text }
        return text.replacing(/&(#x[0-9a-fA-F]+|#\d+|[a-zA-Z]+\d*);/) { match in
            let name = match.1
            if name.hasPrefix("#x") || name.hasPrefix("#X") {
                return UInt32(name.dropFirst(2), radix: 16).flatMap(UnicodeScalar.init).map { String(Character($0)) } ?? ""
            }
            if name.hasPrefix("#") {
                return UInt32(name.dropFirst()).flatMap(UnicodeScalar.init).map { String(Character($0)) } ?? ""
            }
            return entities[String(name)] ?? String(match.0)
        }
    }

    private struct Builder {
        var result: [ArticleBlock] = []
        var spans: [ArticleSpan] = []
        var bold = 0, italic = 0, quote = 0, heading = 0, item = 0
        /// Inside a tag whose text is the article's: outside of one, a blank line ends a paragraph.
        var explicit = 0
        var links: [URL?] = []
        /// The tag being skipped with all it holds, and how deep in it.
        var skipping: (name: String, depth: Int)?
        var caption: String?

        mutating func text(_ raw: Substring) {
            guard skipping == nil, !raw.isEmpty else { return }
            if caption != nil {
                caption! += raw
                return
            }
            // A story without tags: its paragraphs are set apart by blank lines.
            if explicit == 0, raw.contains("\n") {
                let pieces = String(raw).split(separator: /\n\s*\n/, omittingEmptySubsequences: false)
                for (index, piece) in pieces.enumerated() {
                    if index > 0 { flush() }
                    add(piece)
                }
                return
            }
            add(raw)
        }

        private mutating func add(_ raw: Substring) {
            let decoded = ArticleHTML.decode(String(raw))
            var text = decoded.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            guard !text.isEmpty || (decoded.first?.isWhitespace == true && !spans.isEmpty) else { return }
            if decoded.first?.isWhitespace == true, !spans.isEmpty { text = " " + text }
            if decoded.last?.isWhitespace == true, text != " " { text += " " }
            let span = ArticleSpan(text: text, bold: bold > 0, italic: italic > 0, link: links.last ?? nil)
            if var last = spans.last, last.bold == span.bold, last.italic == span.italic, last.link == span.link {
                last.text += span.text
                spans[spans.count - 1] = last
            } else {
                spans.append(span)
            }
        }

        mutating func tag(_ inside: Substring) {
            let closing = inside.hasPrefix("/")
            let body = closing ? inside.dropFirst() : inside
            let name = String(body.prefix { !$0.isWhitespace && $0 != "/" }).lowercased()
            if let skip = skipping {
                if name == skip.name {
                    let depth = skip.depth + (closing ? -1 : 1)
                    skipping = depth == 0 ? nil : (skip.name, depth)
                }
                return
            }
            if ArticleHTML.skipped.contains(name) {
                if !closing, !inside.hasSuffix("/") { skipping = (name, 1) }
                return
            }
            switch name {
            case "figcaption":
                if closing { endCaption() } else { caption = "" }
            case "img":
                image(body)
            case "x-video":
                if let poster = Builder.attribute("poster", in: body).flatMap(Builder.url),
                   let link = Builder.attribute("href", in: body).flatMap(Builder.url) {
                    flush()
                    result.append(.video(poster: poster, link: link))
                }
            case "x-embed":
                if let coded = Builder.attribute("html", in: body), let data = Data(base64Encoded: coded) {
                    flush()
                    let height = Builder.attribute("height", in: body).flatMap { Int($0) } ?? 0
                    result.append(.embed(html: String(decoding: data, as: UTF8.self), height: height))
                }
            case "br":
                if !spans.isEmpty { spans[spans.count - 1].text += "\n" }
            case "hr":
                flush()
                result.append(.rule)
            case "a":
                if closing { _ = links.popLast() } else { links.append(Builder.attribute("href", in: body).flatMap(Builder.url)) }
            case "strong", "b":
                bold = max(0, bold + (closing ? -1 : 1))
            case "em", "i":
                italic = max(0, italic + (closing ? -1 : 1))
            case _ where ArticleHTML.blocks.contains(name):
                flush()
                let step = closing ? -1 : 1
                if name == "blockquote" { quote = max(0, quote + step) }
                if name == "li" { item = max(0, item + step) }
                if name.count == 2, name.hasPrefix("h"), name != "hr" { heading = max(0, heading + step) }
                if ["p", "li", "blockquote"].contains(name) || name.hasPrefix("h") { explicit = max(0, explicit + step) }
            default:
                // A tag of the site's own (ESPN's <photo1>, <alsosee>) or one that changes nothing here.
                break
            }
        }

        /// A picture of the article. The small ones set in the text (a team's logo beside a heading) are left
        /// out, and so is the black bar ESPN draws between two parts of a long article.
        private mutating func image(_ tag: Substring) {
            guard let source = Builder.attribute("src", in: tag).flatMap(Builder.url), heading == 0,
                  !source.path.contains("/teamlogos/"), !source.path.contains("/i/headshots/"),
                  !source.path.hasSuffix("_end_rule.png") else { return }
            if let width = Builder.attribute("width", in: tag).flatMap({ Int($0) }), width < 200 { return }
            flush()
            result.append(.image(source, ""))
        }

        /// The caption goes with the picture before it. The agencies' legal notice is cut off.
        private mutating func endCaption() {
            defer { caption = nil }
            guard var text = caption.map(ArticleHTML.plain), !text.isEmpty, case .image(let url, _)? = result.last else { return }
            if let notice = text.range(of: " NOTE TO USER") { text = String(text[..<notice.lowerBound]) }
            result[result.count - 1] = .image(url, text)
        }

        /// Ends the block being written, if it holds anything.
        mutating func flush() {
            defer { spans = [] }
            guard var first = spans.first else { return }
            first.text = String(first.text.drop(while: \.isWhitespace))
            spans[0] = first
            var last = spans[spans.count - 1]
            while last.text.last?.isWhitespace == true { last.text.removeLast() }
            spans[spans.count - 1] = last
            let kept = spans.filter { !$0.text.isEmpty }
            guard !kept.isEmpty else { return }
            if heading > 0 { result.append(.heading(kept)) }
            else if item > 0 { result.append(.item(kept)) }
            else if quote > 0 { result.append(.quote(kept)) }
            else { result.append(.paragraph(kept)) }
        }

        static func attribute(_ name: String, in tag: Substring) -> String? {
            guard let match = tag.firstMatch(of: try! Regex("\\s\(name)\\s*=\\s*(?:\"([^\"]*)\"|'([^']*)')")) else { return nil }
            return (match.output[1].substring ?? match.output[2].substring).map { ArticleHTML.decode(String($0)) }
        }

        static func url(_ text: String) -> URL? {
            let trimmed = text.trimmingCharacters(in: .whitespaces)
            guard trimmed.hasPrefix("http") else { return nil }
            return URL(string: trimmed.replacingOccurrences(of: "http://", with: "https://"))
        }
    }
}
