import Foundation
import Testing

@testable import TobanKit

private let kitchen = Role(
    name: "Kitchen", icon: 58206, chores: [Chore(name: "Dishes", icon: 59085), Chore(name: "Floor", icon: nil)])
private let bath = Role(name: "Bath", icon: nil, chores: [Chore(name: "Sink", icon: nil)])

@MainActor
struct HouseholdTests {
    /// The names of what is done.
    private func done(_ household: Household) -> [String] {
        household.roles.flatMap { role in role.chores.filter { household.isDone($0, in: role) }.map(\.name) }
    }

    @Test func createJoinAndLeave() async throws {
        let server = try await TestServer.shared.value
        let ann = try await server.person("Ann"), ben = try await server.person("Ben")
        let name = unique("Flat")
        let hers = try await ann.create([kitchen, bath], name: name)
        #expect(hers.name == name)
        #expect(hers.roles.map(\.name) == ["Kitchen", "Bath"])
        #expect(hers.roles[0].icon == 58206)
        #expect(hers.roles[0].chores.map(\.icon) == [59085, nil])
        #expect(hers.roles().map(\.name) == ["Kitchen", "Bath"])
        #expect(hers.flatmates.isEmpty)

        let his = try await ben.join(ann)
        await hers.reload()
        #expect(his.people.map(\.name) == ["Ben", "Ann"])
        #expect(hers.people.map(\.name) == ["Ann", "Ben"])
        // Both phones have to agree on who does what.
        #expect(his.rota(weeks: 53) == hers.rota(weeks: 53))
        #expect(his.roles().map(\.name) == hers.roles(of: hers.flatmates[0]).map(\.name))
        #expect(Set(his.roles().map(\.name) + hers.roles().map(\.name)) == ["Kitchen", "Bath"])

        try await his.leave()
        #expect(ben.account?.wgID == nil)
        await hers.reload()
        #expect(hers.people.map(\.name) == ["Ann"])
    }

    @Test func inviteAndRefuse() async throws {
        let server = try await TestServer.shared.value
        let ann = try await server.person("Ann"), eve = try await server.person("Eve")
        let hers = try await ann.create()
        let first = try await ann.invite()
        #expect(first.link.absoluteString == "\(ann.server.url.absoluteString)/join/\(first.code)")
        #expect(abs(first.expires.timeIntervalSinceNow - 7 * 24 * 3600) < 60)
        #expect(try await ann.invite().code == first.code)
        let second = try await ann.invite(renew: true)

        for wrong in [first.code, "", "ABCDEFGH", ann.account!.wgID!] {
            await #expect(throws: Invite.Refusal.missing) { try await eve.apartment(for: wrong) }
            await #expect(throws: Invite.Refusal.missing) { try await eve.join(with: wrong) }
        }
        #expect(try await eve.apartment(for: second.code) == hers.name)
        #expect(eve.account?.wgID == nil)

        for name in ["B", "C", "D"] { try await server.person(name).join(with: second.code) }
        await #expect(throws: Invite.Refusal.full) { try await eve.join(with: second.code) }
        await #expect(throws: Invite.Refusal.full) { try await ann.invite() }
        #expect(eve.account?.wgID == nil)
    }

    @Test(arguments: [
        "ABCD2345", " abcd-2345 ", "https://toban.jeremydix.com/join/ABCD2345",
        "Move in with us: https://toban.jeremydix.com/join/abcd-2345?from=chat :)",
        "com.jeremydix.toban://join/ABCD2345",
    ])
    func findsTheCode(text: String) {
        #expect(Invite.code(in: text) == "ABCD2345")
        #expect(Invite.readable("ABCD2345") == "ABCD-2345")
        #expect(Invite.code(in: " - ") == nil)
        for old in ["", "WX", "WXYZ6789"] { #expect(Invite.entered(old + text, after: old) == "ABCD2345") }
    }

    @Test func typingFillsTheBoxes() {
        #expect(Invite.entered("ab") == "AB")
        #expect(Invite.entered("ABc", after: "AB") == "ABC")
        #expect(Invite.entered("ABCD-", after: "ABCD") == "ABCD")
        #expect(Invite.entered("ABCD2345x", after: "ABCD2345") == "ABCD2345")
        #expect(Invite.entered("", after: "A") == "")
    }

    @Test func whatFlatmatesChangeArrives() async throws {
        let server = try await TestServer.shared.value
        let vault = MemoryStorage()
        let ann = try await server.person("Ann", vault: vault), ben = try await server.person("Ben")
        let hers = try await ann.create([kitchen, bath])
        let following = [Task { await hers.follow() }, Task { await ann.follow() }]
        defer { following.forEach { $0.cancel() } }
        let his = try await ben.join(ann)
        try await until("Ben") { hers.flatmates.map(\.name) == ["Ben"] }
        try await his.tick([(bath, bath.chores[0])], done: true)
        try await until("the tick") { done(hers) == ["Sink"] }
        try await his.changeRoles { $0.append(Role(name: "Garden", icon: nil)) }
        try await until("the new role") { hers.roles.map(\.name) == ["Kitchen", "Bath", "Garden"] }
        try await his.use(.fixed)
        try await until("the algorithm") { hers.algorithm == .fixed }
        try await his.setActive(false)
        try await until("the time off") { hers.flatmates.isEmpty }
        #expect(!hers.livesAlone)
        try await his.setActive(true)
        try await until("the return") { !hers.flatmates.isEmpty }
        try await his.leave()
        try await until("the move") { hers.people.map(\.name) == ["Ann"] }
        #expect(hers.livesAlone)

        // Her own phone notices what she does on her iPad.
        let iPad = server.phone(vault: vault)
        try await iPad.home().leave()
        try await until("her own move") { ann.account?.wgID == nil }
    }

    @Test func ticksOfBothComeTogether() async throws {
        let server = try await TestServer.shared.value
        let ann = try await server.person("Ann"), ben = try await server.person("Ben")
        let hers = try await ann.create([kitchen, bath])
        let his = try await ben.join(ann)
        try await his.tick([(bath, bath.chores[0])], done: true)
        // At once, not only when the server has answered.
        let saving = Task { try await hers.tick([(kitchen, kitchen.chores[0])], done: true) }
        await Task.yield()
        #expect(done(hers) == ["Dishes"])
        try await saving.value
        #expect(done(hers) == ["Dishes", "Sink"])
    }

    @Test func tickingAndUntickingQuickly() async throws {
        let server = try await TestServer.shared.value
        let hers = try await server.person("Ann").create([kitchen])
        let dishes = kitchen.chores[0]
        let taps = (1...9).map { i in
            Task { try await hers.tick([(kitchen, dishes)], done: i % 2 == 1) }
        }
        for tap in taps { try await tap.value }
        #expect(done(hers) == ["Dishes"])
        await hers.reload()
        #expect(done(hers) == ["Dishes"])
    }

    @Test func aNewWeekStartsWithoutTicks() async throws {
        let server = try await TestServer.shared.value
        let ann = try await server.person("Ann")
        let hers = try await ann.create([kitchen])
        try await hers.tick(kitchen.chores.map { (kitchen, $0) }, done: true)
        struct Plan: Decodable { let id: String, week: Int }
        let admin = try await server.admin()
        let filter = "wg = \"\(ann.account!.wgID!)\""
        let plans: [Plan] = try await admin.records("wg_plans", filter: filter)
        #expect(plans[0].week == Week().number)
        try await admin.update("wg_plans", plans[0].id, ["week": Week().number % 52 + 1])
        await hers.reload()
        #expect(done(hers) == [])
        let now: [Plan] = try await admin.records("wg_plans", filter: filter)
        #expect(now[0].week == Week().number)
    }

    @Test func phonesThatDisagreeAboutTheWeekDoNotTakeTurns() async throws {
        let server = try await TestServer.shared.value
        let ann = try await server.person("Ann")
        let hers = try await ann.create([kitchen])
        struct Plan: Codable { let id: String, week: Int }
        struct Change: Encodable { let week: Int, ticks: [String: [String: Bool]] }
        let admin = try await server.admin()
        let filter = "wg = \"\(ann.account!.wgID!)\""
        func plan() async throws -> Plan { try await admin.records("wg_plans", filter: filter)[0] }
        let id = try await plan().id, other = Week().number % 52 + 1
        let following = Task { await hers.follow() }
        defer { following.cancel() }
        try await admin.update("wg_plans", id, ["week": other])
        for _ in 0..<500 where try await plan().week == other { try await Task.sleep(for: .milliseconds(10)) }
        #expect(try await plan().week == Week().number)

        // Another phone says it is another week, and has a tick for it.
        let tick = Change(week: other, ticks: ["Kitchen": ["Dishes": true, "Floor": false]])
        try await admin.send("PATCH", "api/collections/wg_plans/records/\(id)", body: tick)
        try await until("the tick") { done(hers) == ["Dishes"] }
        try await Task.sleep(for: .milliseconds(300))
        #expect(try await plan().week == other)
        #expect(done(hers) == ["Dishes"])
    }

    @Test func changingRoles() async throws {
        let server = try await TestServer.shared.value
        let ann = try await server.person("Ann"), ben = try await server.person("Ben")
        let hers = try await ann.create([kitchen, bath])
        let his = try await ben.join(ann)
        try await hers.tick([(kitchen, kitchen.chores[0])], done: true)

        // His phone does not know of hers, and neither undoes the other.
        try await hers.changeRoles { roles in
            let i = roles.firstIndex { $0.name == "Kitchen" }!
            roles[i].name = "Cooking"
            roles[i].chores[0].name = "Pots"
            roles[i].chores[0].icon = 58342
        }
        #expect(done(hers) == ["Pots"])
        try await his.changeRoles { $0.append(Role(name: "Garden", icon: 58488)) }
        #expect(his.roles.map(\.name) == ["Cooking", "Bath", "Garden"])
        #expect(his.roles[0].chores.map(\.name) == ["Pots", "Floor"])
        #expect(his.roles[0].chores[0].icon == 58342)
        #expect(done(his) == ["Pots"])

        // Several at once.
        async let first: Void = hers.changeRoles { $0.reverse() }
        async let second: Void = hers.changeRoles { $0.removeAll { $0.name == "Bath" } }
        _ = try await (first, second)
        #expect(hers.roles.map(\.name) == ["Garden", "Cooking"])
        await his.reload()
        #expect(his.roles == hers.roles)

        struct No: Error {}
        await #expect(throws: No.self) { try await hers.changeRoles { _ in throw No() } }
        #expect(his.roles == hers.roles)
    }

    @Test func algorithmAndTimeOff() async throws {
        let server = try await TestServer.shared.value
        let ann = try await server.person("Ann"), ben = try await server.person("Ben")
        let hers = try await ann.create([kitchen, bath])
        let his = try await ben.join(ann)
        await hers.reload()
        try await hers.use(.fixed)
        #expect(hers.roles().map(\.name) == ["Kitchen"])
        try await hers.setActive(false)
        #expect(!hers.isActive)
        #expect(hers.roles().isEmpty)
        #expect(hers.people.map(\.name) == ["Ben"])
        await his.reload()
        #expect(his.algorithm == .fixed)
        #expect(his.roles().map(\.name) == ["Kitchen", "Bath"])
        #expect(his.flatmates.isEmpty)
    }

    @Test func leavingOnAnotherPhone() async throws {
        let server = try await TestServer.shared.value
        let ann = try await server.person("Ann")
        let hers = try await ann.create()
        try await server.admin().send("DELETE", "api/collections/wgs/records/\(ann.account!.wgID!)")
        await hers.reload()
        #expect(ann.account?.wgID == nil)
    }

    @Test func withoutAConnection() async throws {
        let server = try await TestServer()
        let vault = MemoryStorage(), copy = MemoryStorage()
        let session = server.phone(vault: vault, copy: copy)
        try await session.signUp(name: "Ann", email: "ann@example.com", password: password)
        let home = try await session.create([kitchen])
        try await home.tick([(kitchen, kitchen.chores[0])], done: true)
        let following = [Task { await home.follow() }, Task { await session.follow() }]
        defer { following.forEach { $0.cancel() } }

        try await server.outage {
            // Back to what it was, as it is not saved.
            await #expect(throws: URLError.self) { try await home.tick([(kitchen, kitchen.chores[1])], done: true) }
            #expect(done(home) == ["Dishes"])
            await #expect(throws: URLError.self) { try await home.changeRoles { $0 = [] } }
            #expect(home.roles.map(\.name) == ["Kitchen"])
            await #expect(throws: URLError.self) { try await home.use(.random) }
            #expect(home.algorithm == .rotating)

            // Opened anew, it shows what was there last.
            let again = server.phone(vault: vault, copy: copy)
            await again.renew()
            let known = try await again.home()
            #expect(done(known) == ["Dishes"])
            #expect(known.people.map(\.name) == ["Ann"])
            // But not to somebody it knows nothing about.
            copy.write(nil)
            let unknown = try await again.home()
            guard case .failed(let error) = unknown.phase else { throw ApartmentMissing() }
            #expect(isUnreachable(error))
        }
        // Finds its way back, and notices what comes after.
        _ = try await server.person("Ben").join(session)
        try await until("Ben") { home.people.count == 2 }
        #expect(done(home) == ["Dishes"])
    }
}
