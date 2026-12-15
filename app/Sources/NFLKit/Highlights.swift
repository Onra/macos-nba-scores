import Foundation
import NBAKit

/// A video of a YouTube page: its id and its title.
public struct Video: Hashable, Sendable {
    public var id = ""
    public var title = ""

    public var url: URL { URL(string: "https://www.youtube.com/watch?v=\(id)")! }
}

/// The highlights of a game, which the league posts on its YouTube channel after each one: "Minnesota
/// Vikings vs New England Patriots Game Highlights | 2026 NFL Season Week 14". ESPN has no video of a
/// game that plays outside the United States.
public enum Highlights {
    /// What is asked of YouTube: the title the league gives its video.
    /// `round`: the week's name for a playoff game ("Wild Card"), which has no number worth saying.
    public static func query(away: String, home: String, season: Int, week: Int, round: String?) -> String {
        "\(away) vs \(home) Game Highlights \(season) NFL Season \(round ?? "Week \(week)")"
    }

    /// The round of a playoff game, from what ESPN notes of it ("NFC Wild Card Playoffs"): the word the
    /// league's title is told by.
    public static func round(note: String) -> String {
        for name in ["Wild Card", "Divisional", "Championship", "Super Bowl"] where note.localizedCaseInsensitiveContains(name) { return name }
        return "Playoffs"
    }

    /// The search of the league's own channel: what it finds is the league's.
    public static func channelSearch(_ query: String) -> URL? {
        encoded(query).flatMap { URL(string: "https://www.youtube.com/@NFL/search?query=\($0)&hl=en") }
    }

    /// YouTube's own search, for when the video could not be found: the reader picks.
    public static func search(_ query: String) -> URL? {
        encoded(query).flatMap { URL(string: "https://www.youtube.com/results?search_query=\($0)") }
    }

    private static func encoded(_ query: String) -> String? {
        query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed.subtracting(CharacterSet(charactersIn: "&+=?")))
    }

    /// The videos a YouTube page lists, in its order. The page carries them as JSON in a script, written
    /// plainly for a computer and as an escaped string for a phone.
    public static func videos(html: String) -> [Video] {
        guard let json = data(html: html) else { return [] }
        var found: [Video] = []
        func walk(_ value: Any) {
            if let object = value as? [String: Any] {
                for key in ["videoRenderer", "compactVideoRenderer", "videoWithContextRenderer"] {
                    guard let video = object[key] as? [String: Any], let id = video["videoId"] as? String else { continue }
                    let title = (video["title"] ?? video["headline"]) as? [String: Any]
                    let runs = (title?["runs"] as? [[String: Any]])?.compactMap { $0["text"] as? String }.joined()
                    found.append(Video(id: id, title: runs ?? title?["simpleText"] as? String ?? ""))
                }
                object.values.forEach(walk)
            } else if let list = value as? [Any] {
                list.forEach(walk)
            }
        }
        walk(json)
        return found
    }

    static func data(html: String) -> Any? {
        guard let start = html.range(of: "var ytInitialData = ") else { return nil }
        let rest = html[start.upperBound...]
        guard let end = rest.range(of: ";</script>") else { return nil }
        var text = String(rest[..<end.lowerBound])
        if text.hasPrefix("'"), text.hasSuffix("'") { text = unescape(String(text.dropFirst().dropLast())) }
        return try? JSONSerialization.jsonObject(with: Data(text.utf8))
    }

    /// A JavaScript string as it is written, back to what it says: `\x7b` is `{`, `\\` a backslash.
    static func unescape(_ text: String) -> String {
        var out = String.UnicodeScalarView()
        var scalars = text.unicodeScalars.makeIterator()
        func hex(_ count: Int) -> Unicode.Scalar? {
            var digits = ""
            for _ in 0..<count { if let next = scalars.next() { digits.unicodeScalars.append(next) } }
            return UInt32(digits, radix: 16).flatMap(Unicode.Scalar.init)
        }
        while let scalar = scalars.next() {
            guard scalar == "\\" else { out.append(scalar); continue }
            guard let next = scalars.next() else { break }
            switch next {
            case "x": if let decoded = hex(2) { out.append(decoded) }
            case "u": if let decoded = hex(4) { out.append(decoded) }
            case "n": out.append("\n")
            default: out.append(next)
            }
        }
        return String(out)
    }

    /// The league's highlights of a game among the videos of a page: the one that names both teams and
    /// the week. Two teams of a division meet twice a season, so the week counts.
    /// `away`, `home`: the teams' nicknames, "Vikings".
    public static func pick(_ videos: [Video], away: String, home: String, season: Int, week: Int, round: String?) -> Video? {
        func names(_ video: Video) -> Bool {
            !away.isEmpty && !home.isEmpty && video.title.localizedCaseInsensitiveContains(away)
                && video.title.localizedCaseInsensitiveContains(home) && video.title.localizedCaseInsensitiveContains("highlights")
                && video.title.contains(String(season))
        }
        func when(_ video: Video) -> Bool {
            if let round { return round.split(separator: " ").first.map { video.title.localizedCaseInsensitiveContains($0) } ?? true }
            return video.title.firstMatch(of: try! Regex("Week \(week)(?![0-9])")) != nil
        }
        let games = videos.filter { names($0) && when($0) }
        return games.first { $0.title.localizedCaseInsensitiveContains("game highlights") } ?? games.first
    }
}
