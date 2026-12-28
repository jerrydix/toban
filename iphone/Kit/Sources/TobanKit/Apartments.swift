import Foundation
import Observation

/// An apartment as the list of all of them shows it.
public struct Apartment: Identifiable, Decodable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let count: Int
    public let maxMembers: Int
    public var isFull: Bool { count >= maxMembers }
}

/// All apartments, for people who do not live in one yet.
@MainActor
@Observable
public final class Apartments {
    /// By name. Nil until they have been loaded once.
    public private(set) var all: [Apartment]?

    /// Why there is no list yet.
    public private(set) var problem: (any Error)?

    @ObservationIgnored private let session: Session

    public init(session: Session) {
        self.session = session
    }

    /// Keeps the list up to date until the task is cancelled.
    public func follow() async {
        for await _ in session.server.live.changes(of: "wgs/*") { await reload() }
    }

    public func reload() async {
        do {
            all = try await session.server.records("wgs", sort: "name")
            problem = nil
        } catch {
            if !Task.isCancelled { problem = error }
        }
    }

    public enum Refusal: Error { case nameTaken, full, missing }

    private func refusal(_ error: ServerError) -> any Error {
        switch error.result {
        case "taken": Refusal.nameTaken
        case "full": Refusal.full
        case "missing": Refusal.missing
        default: error
        }
    }

    /// Creates an apartment with the user as the first person in it.
    public func create(name: String, roles: [Role]) async throws {
        struct Wishes: Encodable { let name: String, week: Int, roles: [RoleRecord] }
        struct Answer: Decodable { let id: String }
        do {
            let data = try await session.call(
                "wgs", Wishes(name: name, week: Week().number, roles: roles.map(RoleRecord.init)))
            session.moved(to: try JSONDecoder().decode(Answer.self, from: data).id)
        } catch let error as ServerError {
            throw refusal(error)
        }
    }

    public func join(_ apartment: Apartment) async throws {
        do {
            _ = try await session.call("wgs/\(apartment.id)/join")
            session.moved(to: apartment.id)
        } catch let error as ServerError {
            throw refusal(error)
        }
    }
}
