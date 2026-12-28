import Foundation
import Testing

@testable import TobanKit

/// What the Dart version of the app works out, which has to be the same.
private struct Expected: Decodable {
    struct Case: Decodable {
        let algorithm: Algorithm, members: Int, roles: Int, window: Int
        /// For each week the number of the person who has each role.
        let weeks: [String]
    }
    let rotas: [Case]
    /// Date, number of its week, and how many weeks the year of that week has.
    let weeks: [String]

    static let dart: Expected = {
        let file = Bundle.module.url(forResource: "dart", withExtension: "json", subdirectory: "Fixtures")!
        return try! JSONDecoder().decode(Expected.self, from: Data(contentsOf: file))
    }()
}

@Test func rotaIsTheSameAsOnAndroidAndTheWebsite() {
    #expect(Expected.dart.rotas.count == 24)
    for expected in Expected.dart.rotas {
        let people = (0..<expected.members).map { "m\($0)" }
        let roles = (0..<expected.roles).map { "r\($0)" }
        let rota = Rota(
            algorithm: expected.algorithm, people: people, roles: roles, noRepeatWindow: expected.window)
        let weeks = rota.weeks(53).map { week in
            roles.map { role in String(people.firstIndex { week[$0]?.contains(role) ?? false }!) }
                .joined(separator: " ")
        }
        #expect(weeks == expected.weeks, "\(expected.algorithm), \(expected.members) people")
    }
}

@Test func nobodyToWorkAndNothingToDo() {
    #expect(Rota(algorithm: .random, people: [], roles: ["a"], noRepeatWindow: 1).weeks(2) == [[:], [:]])
    #expect(Rota(algorithm: .rotating, people: ["a"], roles: [], noRepeatWindow: 1).weeks(1) == [[:]])
}

@Test func weeksAreCountedAsOnAndroidAndTheWebsite() throws {
    let format = Date.ISO8601FormatStyle(timeZone: .current).year().month().day()
    for line in Expected.dart.weeks {
        let parts = line.split(separator: " ")
        let week = Week(of: try format.parse(String(parts[0])).addingTimeInterval(12 * 60 * 60))
        #expect(week.number == Int(parts[1]), "\(line)")
        #expect(week.allOfYear.count == Int(parts[2]), "\(line)")
    }
}

@Test func daysOfAWeek() {
    let week = Week(53, year: 2026)
    let format = Date.ISO8601FormatStyle(timeZone: .current).year().month().day()
    #expect(week.monday.formatted(format) == "2026-12-28")
    #expect(week.sunday.formatted(format) == "2027-01-03")
}
