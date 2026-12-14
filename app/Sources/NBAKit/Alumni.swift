import Foundation

/// An NBA (or ABA) player who came from a college, with his career.
public struct Alumnus: Codable, Sendable, Equatable, Identifiable {
    /// Basketball-Reference's code.
    public var id: String
    public var name: String
    /// "2018–2027"
    public var years: String
    public var games: Int
    public var points: Int
    public var ppg: String
    public var rpg: String
    public var apg: String
    /// Still playing.
    public var active: Bool
    /// In the Hall of Fame.
    public var hallOfFame: Bool

    /// His page on Basketball-Reference.
    public var page: URL? { URL(string: "https://www.basketball-reference.com/players/\(id.prefix(1))/\(id).html") }
}

/// The NBA players of each college, from Basketball-Reference's college pages.
public enum Alumni {
    /// How many the page shows.
    public static let shown = 10

    /// ESPN's name of a college -> Basketball-Reference's code, where the names differ too much to be matched.
    static let aliases = [
        "miami": "miamifl", "northcarolina": "unc", "pittsburgh": "pitt", "massachusetts": "umass",
        "pennsylvania": "upenn", "ucf": "cflorida", "longbeachstate": "longbeach", "appstate": "appalst",
        "southern": "southernu", "tennesseetech": "tntech", "seattleu": "seattle", "omaha": "neomaha",
        "milwaukee": "wiscmilw", "loyolamaryland": "loyolamd", "umasslowell": "masslowell",
        "ucriverside": "ucriver", "kansascity": "umkc", "southeastmissouristate": "semost",
        "selouisiana": "sela", "ulmonroe": "ulamo", "centralconnecticut": "cconnst", "robertmorris": "robmorpa",
    ]

    /// "University of Hawaiʻi" / "St. John's" -> "hawaii" / "stjohns": a name without its accents, its common words
    /// and its punctuation.
    static func key(_ name: String) -> String {
        Text.normalizedName(name.replacingOccurrences(of: "&", with: " and "))
            .replacing(/\bsaint\b/, with: "st")
            .replacing(/\b(university|of|the|college|at)\b/, with: "")
            .filter { $0.isLetter || $0.isNumber }
    }

    /// Basketball-Reference's index of colleges: name key -> code.
    public static func index(html: String) -> [String: String] {
        var codes: [String: String] = [:]
        for match in html.matches(of: /college=([a-z0-9]+)">\s*([^<]*)</) {
            let key = key(Text.unescape(String(match.2)))
            if codes[key] == nil { codes[key] = String(match.1) }
        }
        return codes
    }

    /// The code of the first of `names` (most precise first) that Basketball-Reference knows: by an alias, by its
    /// name, or by its code itself ("Miami (OH)" is "miamioh").
    public static func code(_ names: [String], index: [String: String]) -> String? {
        let codes = Set(index.values)
        for name in names where !name.isEmpty {
            let key = key(name)
            if let code = aliases[key] ?? index[key] ?? (codes.contains(key) ? key : nil) { return code }
        }
        return nil
    }

    /// The NBA and ABA players of a college page, with how many there are: the most points first.
    public static func parse(html: String) -> (players: [Alumnus], count: Int) {
        let table = Text.table("nba_aba_players", in: html)
        let players: [Alumnus] = Text.rows(table).compactMap { row in
            guard let id = row.firstMatch(of: /data-stat="player" csk="([^"]+)"/).map({ String($0.1) }) else { return nil }
            let from = Text.cell(row, "year_min"), to = Text.cell(row, "year_max")
            // A Hall of Famer's name ends with "*".
            let name = Text.cell(row, "player")
            return Alumnus(
                id: id, name: name.hasSuffix("*") ? String(name.dropLast()).trimmingCharacters(in: .whitespaces) : name,
                years: from == to ? from : "\(from)–\(to)",
                games: Int(Text.cell(row, "g")) ?? 0, points: Int(Text.cell(row, "pts")) ?? 0,
                ppg: Text.cell(row, "pts_per_g"), rpg: Text.cell(row, "trb_per_g"), apg: Text.cell(row, "ast_per_g"),
                active: row.contains("<strong>"), hallOfFame: name.hasSuffix("*"))
        }
        return (players.sorted { $0.points > $1.points }, players.count)
    }
}
