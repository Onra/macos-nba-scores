import Foundation
import NBAKit

/// A week of an NFL season: the league plays by the week, from Thursday to Monday, where the NBA plays
/// by the day.
public struct NFLWeek: Identifiable, Hashable, Codable, Sendable {
    /// The season, by the year it starts, as ESPN and the league name it: the 2026 season ends in 2027.
    public var season = 0
    /// ESPN's season type: 1 preseason, 2 regular season, 3 playoffs.
    public var type = 2
    public var number = 0
    /// "Week 15", "Wild Card", "Super Bowl".
    public var label = ""
    public var start = Date.distantPast
    public var end = Date.distantPast

    public init(season: Int = 0, type: Int = 2, number: Int = 0, label: String = "", start: Date = .distantPast, end: Date = .distantPast) {
        self.season = season
        self.type = type
        self.number = number
        self.label = label
        self.start = start
        self.end = end
    }

    /// "2026-2-15"
    public var id: String { "\(season)-\(type)-\(number)" }

    /// The week's name where there is little room for it: "Week 15", "Championships", "Preseason 2".
    public var title: String {
        if label.contains("Conference") { return "Championships" }
        if label.contains("Divisional") { return "Divisional" }
        if label.contains("Hall of Fame") { return "Hall of Fame" }
        return label.replacingOccurrences(of: "Preseason Week", with: "Preseason")
    }

    /// What stands for the week in a row of weeks: "15", and for the others a few letters.
    public var short: String {
        switch type {
        case 2: return "\(number)"
        case 1: return label.contains("Hall of Fame") ? "HOF" : "P\(label.split(separator: " ").last.flatMap { Int($0) } ?? number)"
        default:
            if label.contains("Wild") { return "WC" }
            if label.contains("Divisional") { return "DIV" }
            if label.contains("Conference") { return "CONF" }
            if label.contains("Super") { return "SB" }
            if label.contains("Pro Bowl") { return "PB" }
            // College football's whole postseason is one week: its bowls, and its playoff among them.
            if label.contains("Bowl") { return "BOWL" }
            return "\(number)"
        }
    }

    /// The Sunday of the week, when most of it is played: the last one before the week ends.
    public var sunday: Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = NFLWeek.eastern
        var day = calendar.startOfDay(for: end.addingTimeInterval(-1))
        for _ in 0..<7 where calendar.component(.weekday, from: day) != 1 {
            day = calendar.date(byAdding: .day, value: -1, to: day) ?? day
        }
        return day
    }

    /// The league's clock: the days and the nights of its games are the East Coast's.
    public static let eastern = TimeZone(identifier: "America/New_York")!

    /// The weeks of a season, as the scoreboard's calendar lists them: preseason, regular season, playoffs.
    public static func calendar(_ json: JSON) -> [NFLWeek] {
        let league = json["leagues"][0]
        let season = league["season"]["year"].int ?? json["season"]["year"].int ?? 0
        var weeks: [NFLWeek] = []
        for part in league["calendar"].array {
            guard let type = part["value"].int, (1...3).contains(type) else { continue }
            for entry in part["entries"].array {
                // College football lists its playoff a second time, as a week numbered 999 inside the
                // weeks of the bowls, whose games the bowls' answer already has.
                guard let number = entry["value"].int, number < 900, let start = Game.tipoff(entry["startDate"].text),
                      let end = Game.tipoff(entry["endDate"].text) else { continue }
                let week = NFLWeek(season: season, type: type, number: number, label: entry["label"].text, start: start, end: end)
                if !weeks.contains(where: { $0.id == week.id }) { weeks.append(week) }
            }
        }
        return weeks.sorted { $0.start < $1.start }
    }
}

public extension [NFLWeek] {
    /// The week being played at a time: the one that holds it, else the next one to come, else the last.
    func current(at date: Date = Date()) -> NFLWeek? {
        first { $0.start <= date && date < $0.end } ?? first { $0.start > date } ?? last
    }
}
