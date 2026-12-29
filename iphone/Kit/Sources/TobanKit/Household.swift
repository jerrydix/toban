import Foundation
import Observation

/// Somebody in the apartment who is available to work.
public struct Person: Identifiable, Hashable, Sendable {
    /// Names are not unique.
    public let id: String
    public let name: String
}

/// The user's own apartment: who lives there, whose turn it is and what is done.
@MainActor
@Observable
public final class Household {
    public enum Phase {
        case loading
        case ready
        case failed(any Error)
    }

    public private(set) var phase = Phase.loading

    /// What the screen shows. Runs ahead of the server while a change is on its
    /// way.
    private var plan: Plan?

    /// The plan as the server last reported it.
    @ObservationIgnored private var saved: Plan?
    private var members: [Member] = []
    public private(set) var week = Week()

    @ObservationIgnored private let session: Session
    @ObservationIgnored private let wgID: String
    @ObservationIgnored private let userID: String

    /// Finishes with the last change that is on its way. Changes are sent one
    /// after the other: ticking and unticking quickly could otherwise arrive in
    /// the wrong order.
    @ObservationIgnored private var saving: Task<Void, any Error>?

    /// How many times loading has begun, and which of them is on the screen. A
    /// slow one must not replace what a later one has brought.
    @ObservationIgnored private var loads = 0
    @ObservationIgnored private var shownLoad = 0

    /// The week the server was last asked to start. Once is enough: if its
    /// answer is another week, this phone's clock is the one that is wrong.
    @ObservationIgnored private var startedWeek: Int?

    public init(session: Session, wgID: String) {
        self.session = session
        self.wgID = wgID
        userID = session.account?.id ?? ""
    }

    private struct Snapshot: Codable {
        let user: String, wg: String
        var plan: Plan
        let members: [Member]
    }

    // MARK: What the pages show

    public var name: String { plan?.apartment ?? "" }
    public var algorithm: Algorithm { plan?.algorithm ?? .rotating }

    /// The roles with their chores, in the order the apartment has set up.
    ///
    /// Apartments that have ticks but no roles, which old versions of the app
    /// could leave behind, get them by name.
    public var roles: [Role] {
        guard let plan, plan.roles.isEmpty else { return plan?.roles ?? [] }
        // The way Dart sorts, as the rota goes by this order.
        func sorted(_ names: some Collection<String>) -> [String] {
            names.sorted { $0.utf16.lexicographicallyPrecedes($1.utf16) }
        }
        return sorted(plan.ticks.keys).map { role in
            Role(name: role, icon: nil, chores: sorted(plan.ticks[role]!.keys).map { Chore(name: $0, icon: nil) })
        }
    }

    public func isDone(_ chore: Chore, in role: Role) -> Bool {
        plan?.ticks[role.name]?[chore.name] ?? false
    }

    private var me: Member? { members.first { $0.user == userID } }

    /// Whether the user is available to work.
    public var isActive: Bool { me?.active ?? true }

    /// Everybody else who is available to work.
    public var flatmates: [Person] {
        members.filter { $0.active && $0.user != userID }.map { Person(id: $0.user, name: $0.name) }
    }

    /// Whether nobody else lives here, not even somebody who is away.
    public var livesAlone: Bool { members.count == 1 }

    /// Everybody who is available to work, the user first.
    public var people: [Person] {
        (me.map { $0.active ? [Person(id: $0.user, name: $0.name)] : [] } ?? []) + flatmates
    }

    /// This week's roles of the user, or of a flatmate.
    public func roles(of person: Person? = nil) -> [Role] {
        let mine = rota(weeks: week.number).last?[person?.id ?? userID] ?? []
        return roles.filter { mine.contains($0.name) }
    }

    /// For each of the first `weeks` of the year, who has which roles.
    public func rota(weeks: Int) -> [[String: [String]]] {
        Rota(
            algorithm: algorithm,
            // By slot and not with the user first, or every phone would have a
            // different result.
            people: members.filter(\.active).map(\.user),
            roles: roles.map(\.name),
            noRepeatWindow: plan?.noRepeatWindow ?? 1
        ).weeks(weeks)
    }

    // MARK: Loading

    /// Loads the apartment and keeps it up to date with what flatmates change,
    /// until the task is cancelled.
    public func follow() async {
        // The server reports no other apartment than the user's own.
        for await _ in session.server.live.changes(of: "wg_plans/*", "members/*") { await load() }
    }

    /// The first load. Shows what this phone saw last while the current state is
    /// on its way, and keeps it if there is no connection.
    public func load() async {
        if plan == nil, let known = remembered {
            show(known.plan, known.members)
        }
        await reload()
    }

    /// Asks the server for the current state. The pages keep what they have if
    /// it does not answer.
    public func reload() async {
        loads += 1
        let load = loads
        do {
            var data: (plan: Plan, members: [Member])?
            // What was loaded while a change was on its way may or may not
            // include it. Showing that would make it jump back for a moment.
            var waitedFor: Task<Void, any Error>?
            repeat {
                waitedFor = saving
                _ = await waitedFor?.result
                data = try await fetch()
                // Every phone notices a new week on its own. The server clears
                // the ticks for the first one and leaves them alone for the
                // others.
                let week = Week().number
                if let plan = data?.plan, plan.week != week, startedWeek != week,
                    let ticks = try? await save("week", ["week": week])
                {
                    startedWeek = week
                    data?.plan.ticks = ticks
                }
                if startedWeek == week { data?.plan.week = week }
            } while waitedFor != saving
            guard load > shownLoad else { return }

            guard let (plan, members) = data else {
                // The apartment is gone, or the user left it on another phone.
                // Finding out where they live now shows the right page.
                session.copy.write(nil)
                try await session.refresh()
                throw ApartmentMissing()
            }
            shownLoad = load
            show(plan, members)
            remember()
        } catch {
            if plan == nil { phase = .failed(error) }
        }
    }

    public func retry() async {
        phase = .loading
        await load()
    }

    /// Nil when the apartment is gone, or the user no longer lives there.
    private func fetch() async throws -> (Plan, [Member])? {
        let filter = "wg = \"\(wgID)\""
        async let plans: [PlanRecord] = session.server.records("wg_plans", filter: filter, expand: "wg")
        async let members: [Member] = session.server.records("members", filter: filter, sort: "slot")
        guard let plan = try await plans.first?.plan else { return nil }
        return (plan, try await members)
    }

    private func show(_ plan: Plan, _ members: [Member]) {
        week = Week()
        var plan = plan
        // Ticks from another week say nothing about this one.
        if plan.week != week.number { plan.ticks = plan.ticks.mapValues { $0.mapValues { _ in false } } }
        saved = plan
        if plan != self.plan { self.plan = plan }
        if members != self.members { self.members = members }
        phase = .ready
    }

    private var remembered: Snapshot? {
        guard let data = session.copy.read(),
            let known = try? JSONDecoder().decode(Snapshot.self, from: data),
            known.user == userID, known.wg == wgID
        else { return nil }
        return known
    }

    private func remember() {
        // Not if they have signed out or moved in the meantime.
        guard let saved, session.account?.id == userID, session.account?.wgID == wgID else { return }
        let snapshot = Snapshot(user: userID, wg: wgID, plan: saved, members: members)
        session.copy.write(try? JSONEncoder().encode(snapshot))
    }

    // MARK: Changing something

    /// Ticks or unticks chores: at once on the screen, then on the server.
    ///
    /// Throws when that did not work, and then the ticks are back to what they
    /// were.
    public func tick(_ chores: [(Role, Chore)], done: Bool) async throws {
        var changes: Ticks = [:]
        for (role, chore) in chores {
            changes[role.name, default: [:]][chore.name] = done
            plan?.ticks[role.name, default: [:]][chore.name] = done
        }
        try await queue { [changes] in
            // What flatmates have ticked in the meantime comes along.
            let ticks = try await self.save("ticks", ["ticks": changes])
            return { $0.ticks = ticks }
        }
    }

    /// Changes the roles: at once on the screen, then on the server.
    ///
    /// `change` runs twice, on what the screen shows and on what the server has
    /// by then, so that it does not undo what a flatmate has changed in between.
    /// It has to find roles by name, and may throw when it no longer fits.
    public func changeRoles(_ change: @escaping (inout [Role]) throws -> Void) async throws {
        guard var plan else { return }
        try change(&plan.roles)
        self.plan = plan
        try await queue {
            guard var current = try await self.fetch()?.0 else { throw ApartmentMissing() }
            try change(&current.roles)
            let ticks = try await self.save("roles", ["roles": current.roles.map(RoleRecord.init)])
            // Under their new names from now on.
            let roles = current.roles.map { RoleRecord($0).role }
            return { ($0.ticks, $0.roles) = (ticks, roles) }
        }
    }

    public func use(_ algorithm: Algorithm) async throws {
        guard let id = plan?.id else { return }
        plan?.algorithm = algorithm
        try await queue {
            try await self.session.server.update("wg_plans", id, ["algorithm": algorithm])
            return { $0.algorithm = algorithm }
        }
    }

    public func setActive(_ active: Bool) async throws {
        guard let me else { return }
        try await session.server.update("members", me.id, ["active": active])
        await reload()
    }

    /// Leaves the apartment, which is deleted when nobody is left.
    public func leave() async throws {
        _ = try await session.call("leave")
        session.copy.write(nil)
        session.moved(to: nil)
    }

    /// Runs `send` once everything before it is done. It returns what is
    /// different on the server now. Without success the plan goes back to what
    /// it was.
    private func queue(_ send: @escaping () async throws -> (inout Plan) -> Void) async throws {
        let previous = saving
        let current = Task {
            _ = await previous?.result
            let apply = try await send()
            if saved != nil { apply(&saved!) }
        }
        saving = current
        let result = await current.result
        // Not while another one is on its way: it would jump back until then.
        if saving == current {
            plan = saved
            remember()
        }
        try result.get()
    }

    private func save(_ function: String, _ body: any Encodable) async throws -> Ticks {
        struct Answer: Decodable { let ticks: TicksRecord }
        let data = try await session.call(function, body)
        return try JSONDecoder().decode(Answer.self, from: data).ticks.ticks
    }
}

struct ApartmentMissing: Error {}
