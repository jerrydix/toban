import Foundation

/// Weeks the way calendars in Europe count them: from Monday, and the first one
/// is the one with the year's first Thursday.
///
/// All phones in an apartment have to agree on the week, so this does not
/// follow the region set on the phone.
public struct Week: Equatable, Sendable {
    public let number: Int

    /// The year the week belongs to. Around New Year this is not always the one
    /// in the calendar: 1 January 2027 is still in week 53 of 2026.
    public let year: Int

    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = .current
        return calendar
    }

    public init(of date: Date = .now) {
        let parts = Self.calendar.dateComponents([.weekOfYear, .yearForWeekOfYear], from: date)
        number = parts.weekOfYear!
        year = parts.yearForWeekOfYear!
    }

    init(_ number: Int, year: Int) {
        self.number = number
        self.year = year
    }

    /// All 52 or 53 weeks of the same year.
    public var allOfYear: [Week] {
        // 28 December is always in the last one.
        let end = Self.calendar.date(from: DateComponents(year: year, month: 12, day: 28))!
        return (1...Week(of: end).number).map { Week($0, year: year) }
    }

    public var monday: Date {
        Self.calendar.date(from: DateComponents(weekday: 2, weekOfYear: number, yearForWeekOfYear: year))!
    }

    public var sunday: Date {
        Self.calendar.date(byAdding: .day, value: 6, to: monday)!
    }
}
