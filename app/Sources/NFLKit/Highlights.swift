import Foundation
import LeagueKit
import NBAKit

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
