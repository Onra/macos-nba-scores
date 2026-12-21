import Foundation

/// What a player's contracts add up to: the pay already earned, and the pay to come.
public struct Earnings: Hashable, Sendable {
    /// A season under contract.
    public struct Year: Hashable, Sendable {
        public var year = 0
        public var label = ""
        public var amount = 0
        /// The season hangs on an option.
        public var option = false

        public init(year: Int, label: String, amount: Int, option: Bool = false) {
            self.year = year
            self.label = label
            self.amount = amount
            self.option = option
        }
    }

    public var earned = 0
    public var toCome = 0
    /// The first and the last season counted: "2019-20", "2029-30".
    public var from = ""
    public var through = ""
    /// One of the seasons to come hangs on an option.
    public var options = false

    public var total: Int { earned + toCome }
    /// The part already earned, from 0 to 1.
    public var share: Double { total > 0 ? Double(earned) / Double(total) : 0 }

    /// The seasons before `current` are earned, those after it are to come, and `current` is split by
    /// the part of it that is `played` (0 to 1). Nil without a paid season.
    public static func sum(_ years: [Year], current: Int, played: Double) -> Earnings? {
        let paid = years.filter { $0.amount > 0 }.sorted { $0.year < $1.year }
        guard let first = paid.first, let last = paid.last else { return nil }
        var sum = Earnings(from: first.label, through: last.label)
        let played = min(max(played, 0), 1)
        for year in paid {
            let part = year.year < current ? year.amount : year.year > current ? 0 : Int((Double(year.amount) * played).rounded())
            sum.earned += part
            sum.toCome += year.amount - part
            if year.year > current, year.option { sum.options = true }
        }
        return sum
    }
}

/// Where a league is in its season of pay: salaries are paid along the regular season.
public enum PayClock {
    /// The NBA's season, by the year it ends: it turns on 1 July, and is played from late October to mid-April.
    public static func nba(now: Date = Date()) -> (season: Int, played: Double) {
        let (year, month) = parts(now)
        let season = month >= 7 ? year + 1 : year
        return (season, played(now, from: (season - 1, 10, 21), to: (season, 4, 12)))
    }

    /// The NFL's season, by the year it starts: it turns in March, and is played from September to early January.
    public static func nfl(now: Date = Date()) -> (season: Int, played: Double) {
        let (year, month) = parts(now)
        let season = month >= 3 ? year : year - 1
        return (season, played(now, from: (season, 9, 10), to: (season + 1, 1, 5)))
    }

    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        return calendar
    }()

    private static func parts(_ date: Date) -> (Int, Int) {
        let parts = calendar.dateComponents([.year, .month], from: date)
        return (parts.year ?? 0, parts.month ?? 1)
    }

    private static func played(_ now: Date, from: (Int, Int, Int), to: (Int, Int, Int)) -> Double {
        guard let start = calendar.date(from: DateComponents(year: from.0, month: from.1, day: from.2)),
              let end = calendar.date(from: DateComponents(year: to.0, month: to.1, day: to.2)), end > start else { return 0 }
        return min(max(now.timeIntervalSince(start) / end.timeIntervalSince(start), 0), 1)
    }
}

public extension PlayerCard {
    /// The sum of his salaries, the seasons to come with their options.
    func earnings(now: Date = Date()) -> Earnings? {
        let clock = PayClock.nba(now: now)
        return Earnings.sum(salaries.map { Earnings.Year(year: $0.year, label: $0.season, amount: $0.amount, option: !$0.option.isEmpty) },
                            current: clock.season, played: clock.played)
    }
}
