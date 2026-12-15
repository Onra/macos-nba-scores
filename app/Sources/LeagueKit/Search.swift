import Foundation
import NBAKit

public enum LeagueSearch {
    /// The teams and players of a league in ESPN's site search, in its order, teams first.
    /// `league`: ESPN's name of the league, "nfl".
    public static func parse(_ json: JSON, league: String, limit: Int = 12) -> [SearchResult] {
        var teams: [SearchResult] = [], players: [SearchResult] = []
        for group in json["results"].array {
            guard let kind = SearchResult.Kind(rawValue: group["type"].text), kind != .coach else { continue }
            for content in group["contents"].array where content["defaultLeagueSlug"].text == league {
                // "s:20~l:28~a:4262921" -> "4262921" ("a" for an athlete, "t" for a team)
                let marker = kind == .team ? "~t:" : "~a:"
                guard let range = content["uid"].text.range(of: marker) else { continue }
                let target = String(content["uid"].text[range.upperBound...].prefix(while: \.isNumber))
                guard !target.isEmpty else { continue }
                let result = SearchResult(kind: kind, target: target, name: content["displayName"].text,
                                          subtitle: kind == .team ? "" : content["subtitle"].text,
                                          image: URL(string: content["image"]["default"].text))
                if kind == .team { teams.append(result) } else { players.append(result) }
            }
        }
        return Array((teams + players).prefix(limit))
    }

    public static func url(_ query: String) -> URL? {
        let query = query.trimmingCharacters(in: .whitespaces)
        guard query.count >= 2,
              let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed.subtracting(CharacterSet(charactersIn: "&+=?")))
        else { return nil }
        return URL(string: "https://site.web.api.espn.com/apis/search/v2?limit=25&query=\(encoded)")
    }
}
