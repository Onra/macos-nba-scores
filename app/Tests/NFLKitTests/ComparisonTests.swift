import Foundation
import NBAKit
import Testing
@testable import LeagueKit

@Suite struct AthleteComparisonTests {
    @Test func whichFiguresAreBetterLow() {
        #expect(Comparison.rule(table: "passing", label: "INT") == .lower)
        #expect(Comparison.rule(table: "passing", label: "YDS") == .higher)
        #expect(Comparison.rule(table: "defensive", label: "INT") == .higher)
        #expect(Comparison.rule(table: "rushing", label: "FUM") == .lower)
        #expect(Comparison.rule(table: "career-batting", label: "SO") == .lower)
        #expect(Comparison.rule(table: "career-pitching", label: "ERA") == .lower)
        #expect(Comparison.rule(table: "career-pitching", label: "SO") == .higher)
        #expect(Comparison.rule(table: "goaltender", label: "GAA") == .lower)
        #expect(Comparison.rule(table: "goaltender", label: "SV%") == .higher)
        #expect(Comparison.rule(table: "center", label: "PIM") == .none)
        #expect(Comparison.rule(table: "averages", label: "TO") == .lower)
        #expect(Comparison.rule(highlight: "Goals Against Average") == .lower)
        #expect(Comparison.rule(highlight: "ERA") == .lower)
        #expect(Comparison.rule(highlight: "INT") == .none)
        #expect(Comparison.rule(highlight: "Touchdowns") == .higher)
        #expect(Comparison.rule(highlight: "Wins-Losses-Overtime Losses") == .none)
    }

    @Test func twoQuarterbacks() {
        var a = AthleteCard(), b = AthleteCard()
        a.position = "Quarterback"; b.position = "Quarterback"
        a.highlightsTitle = "2026 regular season stats"; b.highlightsTitle = "2026 regular season stats"
        a.highlights = [AthleteHighlight(label: "Pass Yards", value: "3,746", rank: "8th"), AthleteHighlight(label: "INT", value: "9", rank: "Tied-14th")]
        b.highlights = [AthleteHighlight(label: "Pass Yards", value: "3,668", rank: "10th"), AthleteHighlight(label: "QBR", value: "75.4", rank: "-")]
        a.career = [CareerTable(name: "passing", title: "Passing", labels: ["GP", "YDS", "INT"], totals: ["141", "39,685", "94"]),
                    CareerTable(name: "receiving", title: "Receiving", labels: ["GP", "REC"], totals: ["141", "3"])]
        b.career = [CareerTable(name: "passing", title: "Passing", labels: ["GP", "YDS", "INT"], totals: ["143", "33,770", "108"])]
        let comparison = Comparison(a, b)
        #expect(comparison.sections.map(\.title) == ["Profile", "2026 regular season", "Career · Passing"])
        let season = comparison.sections[1]
        #expect(season.rows.map(\.label) == ["Pass Yards", "INT", "QBR"])
        #expect(season.rows[0].lead == -1)
        #expect(season.rows[0].leftNote == "8th")
        #expect(season.rows[1].lead == 0)
        #expect(season.rows[2].left == "–")
        #expect(season.rows[2].rightNote == "")
        #expect(comparison.sections[2].rows.map(\.lead) == [1, -1, -1])
    }

    @Test func aTableOfTheSameColumnsUnderAnotherName() {
        var a = AthleteCard(), b = AthleteCard()
        a.career = [CareerTable(name: "center", title: "Regular Season ", labels: ["GP", "G", "PIM"], totals: ["835", "437", "350"])]
        b.career = [CareerTable(name: "leftwing", title: "Regular Season ", labels: ["GP", "G", "PIM"], totals: ["700", "300", "500"])]
        let comparison = Comparison(a, b)
        #expect(comparison.sections.map(\.title) == ["Regular Season"])
        #expect(comparison.sections[0].rows.map(\.lead) == [-1, -1, 0])
        // A skater and a goaltender share no table.
        b.career = [CareerTable(name: "goaltender", title: "Regular Season ", labels: ["GP", "GAA"], totals: ["648", "2.58"])]
        #expect(Comparison(a, b).sections.isEmpty)
    }
}
