import Foundation

/// NBA.com's pages of games: what the NBA app opens when a link to one is followed.
/// ESPN and NBA.com number the games differently, so a game is found there by its day and its two teams.
public enum NBAGames {
    /// NBA.com's page of the games of a day, which is a US Eastern date there as on ESPN.
    public static func dayURL(_ day: String) -> URL? {
        guard GameDay.isKey(day) else { return nil }
        return URL(string: "https://www.nba.com/games?date=\(day.prefix(4))-\(day.dropFirst(4).prefix(2))-\(day.suffix(2))")
    }

    /// What a game is found by: the nicknames of its two teams, which ESPN and NBA.com write alike.
    public static func key(away: String, home: String) -> String {
        "\(away.lowercased())@\(home.lowercased())"
    }

    /// The page of each game a day's page lists ("https://www.nba.com/game/bos-vs-bkn-0022600349"), by its
    /// key. The page keeps its games as JSON, for its own scripts.
    public static func pages(html: String) -> [String: String] {
        guard let start = html.range(of: "<script id=\"__NEXT_DATA__\""),
              let open = html[start.upperBound...].firstIndex(of: ">"),
              let end = html[open...].range(of: "</script>"),
              let json = try? JSON(data: Data(html[html.index(after: open)..<end.lowerBound].utf8)) else { return [:] }
        var pages: [String: String] = [:]
        for module in json["props"]["pageProps"]["gameCardFeed"]["modules"].array {
            for card in module["cards"].array {
                let game = card["cardData"]
                let away = game["awayTeam"]["teamName"].text, home = game["homeTeam"]["teamName"].text
                let page = game["shareUrl"].text
                guard !away.isEmpty, !home.isEmpty, page.hasPrefix("https://www.nba.com/game/") else { continue }
                pages[key(away: away, home: home)] = page
            }
        }
        return pages
    }
}
