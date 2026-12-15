import Foundation
import Testing
@testable import LeagueKit
@testable import NFLKit

private func page(_ name: String) throws -> String {
    let url = try #require(Bundle.module.url(forResource: name, withExtension: "html", subdirectory: "Fixtures"))
    return try String(contentsOf: url, encoding: .utf8)
}

@Suite struct HighlightsTests {
    @Test func whatIsAskedOfYouTube() {
        let query = Highlights.query(away: "Minnesota Vikings", home: "New England Patriots", season: 2026, week: 14, round: nil)
        #expect(query == "Minnesota Vikings vs New England Patriots Game Highlights 2026 NFL Season Week 14")
        #expect(Highlights.query(away: "A", home: "B", season: 2026, week: 1, round: "Wild Card").hasSuffix("2026 NFL Season Wild Card"))
        #expect(YouTube.channelSearch(query, channel: League.nfl.channel)?.absoluteString
            == "https://www.youtube.com/@NFL/search?query=Minnesota%20Vikings%20vs%20New%20England%20Patriots%20Game%20Highlights%202026%20NFL%20Season%20Week%2014&hl=en")
        #expect(YouTube.search(query)?.absoluteString.hasPrefix("https://www.youtube.com/results?search_query=Minnesota%20Vikings") == true)
    }

    @Test func theVideosOfAPhonesPageAndOfAComputers() throws {
        for name in ["youtube-phone", "youtube-computer"] {
            let videos = YouTube.videos(html: try page(name))
            #expect(videos.count == 8, "\(name)")
            #expect(videos.first == Video(id: "79_H9Smw_rM", title: "Minnesota Vikings vs New England Patriots Game Highlights | 2026 NFL Season Week 14"), "\(name)")
            // A title with a character the page escapes.
            #expect(videos.contains { $0.title == "Josh Allen Every Throw & Run | Week 14" }, "\(name)")
        }
        #expect(YouTube.videos(html: "<html>nothing</html>").isEmpty)
    }

    @Test func theGamesOwnVideo() throws {
        let videos = YouTube.videos(html: try page("youtube-phone"))
        let found = Highlights.pick(videos, away: "Vikings", home: "Patriots", season: 2026, week: 14, round: nil)
        #expect(found?.id == "79_H9Smw_rM")
        #expect(found?.url.absoluteString == "https://www.youtube.com/watch?v=79_H9Smw_rM")
        // Neither the ending of the game nor its preview, which name the teams too.
        #expect(Highlights.pick(videos, away: "Bills", home: "Patriots", season: 2026, week: 13, round: nil)?.id == "i4tYnf3BbyY")
        // A title that says "Highlights" and not "Game Highlights".
        #expect(Highlights.pick(videos, away: "Vikings", home: "Packers", season: 2026, week: 10, round: nil)?.id == "l8WKDp6IfQA")
    }

    @Test func theWeekCounts() throws {
        let videos = YouTube.videos(html: try page("youtube-phone"))
        // The same teams in another week, or another season: not this video.
        #expect(Highlights.pick(videos, away: "Vikings", home: "Patriots", season: 2026, week: 1, round: nil) == nil)
        #expect(Highlights.pick(videos, away: "Vikings", home: "Patriots", season: 2025, week: 14, round: nil) == nil)
        #expect(Highlights.pick(videos, away: "Vikings", home: "Bears", season: 2026, week: 14, round: nil) == nil)
        let playoffs = [Video(id: "abcdefghijk", title: "Green Bay Packers vs. Philadelphia Eagles Game Highlights | NFL 2026 Season Wild Card Weekend")]
        #expect(Highlights.pick(playoffs, away: "Packers", home: "Eagles", season: 2026, week: 1, round: "Wild Card")?.id == "abcdefghijk")
        #expect(Highlights.pick(playoffs, away: "Packers", home: "Eagles", season: 2026, week: 2, round: "Divisional Round") == nil)
    }

    @Test func aJavaScriptStringBackToWhatItSays() {
        #expect(YouTube.unescape(#"\x7b\x22a\x22:\x22b \\\x22c\\\x22\x22\x7d"#) == #"{"a":"b \"c\""}"#)
        #expect(YouTube.unescape(#"it\x27s & more"#) == "it's & more")
    }
}
