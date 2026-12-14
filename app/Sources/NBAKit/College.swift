import Foundation

/// A college: its men's basketball team on ESPN, the team and its university on Wikipedia.
public struct College: Codable, Sendable, Equatable {
    /// ESPN's id of its men's team, when ESPN has it.
    public var id = ""
    /// "Kentucky Wildcats"
    public var team = ""
    /// "Kentucky": ESPN's name of the college.
    public var location = ""
    /// "0033a0"
    public var color = ""
    public var logo: URL?
    /// "3-1 · 1st in SEC": its men's team this season.
    public var season = ""
    /// "University of Kentucky"
    public var university = ""
    /// "Public land-grant research university"
    public var kind = ""
    /// "Lexington, Kentucky"
    public var city = ""
    public var latitude: Double?
    public var longitude: Double?
    public var founded = ""
    /// "35,952"
    public var students = ""
    /// The opening of its Wikipedia article.
    public var summary = ""
    public var conference = ""
    /// "Rupp Arena · 20,545"
    public var arena = ""
    public var coach = ""
    /// "2,444–784"
    public var allTime = ""
    /// The years of its NCAA titles.
    public var championships: [String] = []
    public var finalFours = 0
    public var wikipedia: URL?
    /// Its NBA players with the most points, and how many it has had.
    public var alumni: [Alumnus] = []
    public var alumniCount = 0
    /// Its page on Basketball-Reference.
    public var alumniPage: URL?

    public init() {}

    /// The team on ESPN's college basketball API.
    public mutating func setTeam(_ json: JSON) {
        let t = json["team"]
        guard t["id"].exists else { return }
        id = t["id"].text
        team = t["displayName"].text
        location = t["location"].text
        color = t["color"].text
        logo = t["logos"].array.first { $0["rel"].array.contains { $0.text == "default" } }.flatMap { URL(string: $0["href"].text) }
            ?? URL(string: t["logos"][0]["href"].text)
        season = [t["record"]["items"][0]["summary"].text, t["standingSummary"].text].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// The infobox of the team's article: its arena, conference, coach and titles.
    public mutating func setTeamArticle(_ wikitext: String) {
        let box = Wiki.infobox(wikitext)
        conference = Wiki.clean(box["conference"] ?? "")
        // The first arena of those it plays in, with its capacity.
        let home = Wiki.clean(box["arena"] ?? "").components(separatedBy: ", ")[0]
        arena = [home, Wiki.clean(box["capacity"] ?? "")].filter { !$0.isEmpty }.joined(separator: " · ")
        coach = Wiki.clean(box["coach"] ?? box["headcoach"] ?? "")
        let wins = Wiki.clean(box["alltimewins"] ?? ""), losses = Wiki.clean(box["alltimelosses"] ?? "")
        allTime = wins.isEmpty || losses.isEmpty ? "" : "\(wins)–\(losses)"
        championships = Wiki.years(box["ncaachampion"] ?? "")
        finalFours = Wiki.years(box["ncaafinalfour"] ?? "").count
        city = College.town(Wiki.clean(box["location"] ?? ""))
    }

    /// The university named by the team's article: its link, or its name when it has none.
    public static func university(teamArticle wikitext: String) -> String? {
        let value = Wiki.infobox(wikitext)["university"] ?? ""
        let name = Wiki.linkTarget(value) ?? Wiki.clean(value)
        return name.isEmpty ? nil : name
    }

    /// The place the map shows when the university's page has none: the team's town, its first link.
    public static func town(teamArticle wikitext: String) -> String? {
        Wiki.linkTarget(Wiki.infobox(wikitext)["location"] ?? "")
    }

    /// The coordinates of a page of `pageURL`.
    public mutating func setPlace(_ json: JSON) {
        let page = json["query"]["pages"][0]
        latitude = page["coordinates"][0]["lat"].double
        longitude = page["coordinates"][0]["lon"].double
    }

    static func town(_ text: String) -> String {
        text.replacing(/,\s*(United States|U\.S\.|USA)$/, with: "")
    }

    /// The university's page, asked for with its coordinates, description, intro and infobox.
    public mutating func setUniversity(_ json: JSON) {
        let page = json["query"]["pages"][0]
        guard page["title"].exists, !page["missing"].exists else { return }
        university = page["title"].text
        wikipedia = Wiki.url(university)
        latitude = page["coordinates"][0]["lat"].double
        longitude = page["coordinates"][0]["lon"].double
        // Without the pronunciation, which leaves "( ghən-ZAG-ə; GU)".
        summary = page["extract"].text.replacing(/\s\(\s[^)]*\)/, with: "")
        let box = Wiki.infobox(page["revisions"][0]["slots"]["main"]["content"].text)
        founded = Wiki.clean(box["established"] ?? box["founded"] ?? "").firstMatch(of: /\b(?:1[6-9]|20)\d\d\b/).map { String($0.0) } ?? ""
        students = Wiki.clean(box["students"] ?? "").firstMatch(of: /\d[\d,]*/).map { String($0.0) } ?? ""
        let type = Wiki.clean(box["type"] ?? "")
        // The description is "Public university in Lexington, Kentucky, U.S.": the kind before " in ".
        let described = page["description"].text.components(separatedBy: " in ").first ?? ""
        kind = type.isEmpty || type.count > 60 ? described : type.prefix(1).uppercased() + type.dropFirst()
        var town = Wiki.clean(box["city"] ?? "")
        let state = Wiki.clean(box["state"] ?? "")
        if !town.isEmpty, !town.contains(","), !state.isEmpty { town += ", \(state)" }
        if !town.isEmpty { city = College.town(town) }
    }

    /// ESPN's list of men's teams -> their ids, by the key (`Alumni.key`) of each of their names, the college's
    /// own first ("Florida State", "UConn", "Maine"), and by the title of their Wikipedia article.
    public static func teamIndex(_ json: JSON) -> [String: String] {
        let teams = json["sports"][0]["leagues"][0]["teams"].array.map { $0["team"] }
        var index: [String: String] = [:]
        for field in ["location", "shortDisplayName", "displayName"] {
            for team in teams {
                let key = Alumni.key(team[field].text)
                if !key.isEmpty, index[key] == nil { index[key] = team["id"].text }
            }
        }
        for team in teams { index[teamArticle(team["displayName"].text)] = team["id"].text }
        return index
    }

    /// The team's article: "Kentucky Wildcats men's basketball".
    public static func teamArticle(_ team: String) -> String {
        "\(team) men's basketball"
    }

    /// Where the map puts it: the university, or nothing.
    public var coordinate: (latitude: Double, longitude: Double)? {
        guard let latitude, let longitude else { return nil }
        return (latitude, longitude)
    }

    /// What the page is called: the university, or the team.
    public var title: String { university.isEmpty ? team : university }
}

/// Wikipedia: its API answers the source of an article, the infobox of which says the facts.
public enum Wiki {
    static let api = "https://en.wikipedia.org/w/api.php?format=json&formatversion=2&redirects=1&action=query"

    /// The opening section of an article, where the infobox is.
    public static func openingURL(_ title: String) -> URL {
        URL(string: "\(api)&prop=revisions&rvprop=content&rvslots=main&rvsection=0&titles=\(escape(title))")!
    }

    /// An article's opening section with its coordinates, description and first sentences.
    public static func pageURL(_ title: String) -> URL {
        URL(string: "\(api)&prop=revisions%7Ccoordinates%7Cextracts%7Cdescription&rvprop=content&rvslots=main&rvsection=0"
            + "&exintro=1&explaintext=1&exsentences=3&titles=\(escape(title))")!
    }

    /// The best match of a search, among articles.
    public static func searchURL(_ text: String) -> URL {
        URL(string: "\(api)&list=search&srnamespace=0&srlimit=1&srsearch=\(escape(text))")!
    }

    public static func url(_ title: String) -> URL? {
        URL(string: "https://en.wikipedia.org/wiki/" + escape(title.replacingOccurrences(of: " ", with: "_")))
    }

    static func escape(_ text: String) -> String {
        text.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(CharacterSet(charactersIn: "-._~"))) ?? text
    }

    /// The source of the article in an answer of `openingURL`, and its title (after redirects); nil when it is missing.
    public static func opening(_ json: JSON) -> (title: String, text: String)? {
        let page = json["query"]["pages"][0]
        guard !page["missing"].exists, let text = page["revisions"][0]["slots"]["main"]["content"].string else { return nil }
        return (page["title"].text, text)
    }

    public static func searchHit(_ json: JSON) -> String? {
        json["query"]["search"][0]["title"].string
    }

    /// The fields of the first infobox, raw, by their name in lowercase without "_": "NCAA_champion" is "ncaachampion".
    public static func infobox(_ wikitext: String) -> [String: String] {
        guard let start = wikitext.range(of: "{{Infobox", options: .caseInsensitive) else { return [:] }
        var fields: [String: String] = [:]
        var part = ""
        var depth = 0
        var chars = wikitext[start.upperBound...].makeIterator()
        var previous: Character = " "
        func flush() {
            let pair = part.split(separator: "=", maxSplits: 1)
            if pair.count == 2 {
                let key = pair[0].lowercased().filter { $0 != "_" && !$0.isWhitespace }
                fields[key] = pair[1].trimmingCharacters(in: .whitespacesAndNewlines)
            }
            part = ""
        }
        while let c = chars.next() {
            // Pairs of braces and brackets open and close templates and links, whose "|" are their own.
            if (c == "{" || c == "[") && previous == c {
                depth += 1
                previous = " "
                part.append(c)
                continue
            }
            if (c == "}" || c == "]") && previous == c {
                if depth == 0 {
                    part.removeLast()
                    flush()
                    return fields
                }
                depth -= 1
                previous = " "
                part.append(c)
                continue
            }
            if c == "|" && depth == 0 { flush() } else { part.append(c) }
            previous = c
        }
        flush()
        return fields
    }

    /// The first link of a field: its target, not its text.
    public static func linkTarget(_ value: String) -> String? {
        value.firstMatch(of: /\[\[([^\]|#]+)/).map { String($0.1).trimmingCharacters(in: .whitespaces) }
    }

    /// The years of a field: "[[1948 NCAA … game|1948]], 1949" is 1948 and 1949.
    static func years(_ value: String) -> [String] {
        clean(value).matches(of: /\b(?:18|19|20)\d\d\b/).map { String($0.0) }
    }

    /// The text a reader sees of a field: links as their text, references, comments and most templates gone.
    public static func clean(_ value: String) -> String {
        var text = value
            .replacing(/<!--.*?-->/.dotMatchesNewlines(), with: "")
            .replacing(/<ref[^>]*\/>/, with: "")
            .replacing(/<ref[^>]*>.*?<\/ref>/.dotMatchesNewlines(), with: "")
            .replacing(/<br\s*\/?>/, with: ", ")
            .replacing(/<[^>]+>/, with: "")
            .replacing(/\[\[(?:[^\]|]*\|)?([^\]]*)\]\]/) { String($0.1) }
            .replacing(/\[https?:[^ \]]+ ?([^\]]*)\]/) { String($0.1) }
            .replacing(/'''?/, with: "")
        // Templates, innermost first.
        while let match = text.firstMatch(of: /\{\{([^{}]*)\}\}/) {
            text.replaceSubrange(match.range, with: template(String(match.1)))
        }
        return text
            .replacing(/&nbsp;/, with: " ")
            .replacing(/\s+/, with: " ")
            .replacing(/\s+([,;)])/) { String($0.1) }
            .trimmingCharacters(in: CharacterSet(charactersIn: " ,;"))
    }

    /// What a template shows, for the few that say a fact; nothing for the others.
    static func template(_ body: String) -> String {
        let parts = body.split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
        let name = parts[0].lowercased()
        let args = parts.dropFirst().filter { !$0.contains("=") && !$0.isEmpty }
        switch name {
        case _ where name.hasPrefix("start date") || name.hasPrefix("founded") || name.hasPrefix("established"):
            return args.first ?? ""
        case "nowrap", "nobr", "small", "nowrap begin", "abbr", "lang":
            return args.first ?? ""
        case "hlist", "flatlist", "ubl", "unbulleted list", "plainlist":
            return args.joined(separator: ", ")
        case "cvt", "convert":
            return args.prefix(2).joined(separator: " ")
        default:
            return ""
        }
    }
}
