import Foundation

/// What lets others move in with the user: a code to type, and a link with it.
public struct Invite: Equatable, Sendable {
    public let code: String
    public let link: URL
    public let expires: Date

    /// `code` in two parts, which are easier to read and to type.
    public static func readable(_ code: String) -> String {
        let half = code.count / 2
        return "\(code.prefix(half))-\(code.dropFirst(half))"
    }

    /// The code in `text`, which can also be the link. Nil if there is nothing.
    public static func code(in text: String) -> String? {
        let link = text.firstMatch(of: /\/join\/([\w\-]+)/)?.1
        let code = (link.map(String.init) ?? text).uppercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber) }
        return code.isEmpty ? nil : code
    }

    /// How long the codes of pb_hooks/wg.js are.
    public static let codeLength = 8

    /// What there is of a code once somebody has turned `old` into `text`, by
    /// typing or by pasting.
    public static func entered(_ text: String, after old: String = "") -> String {
        // A whole code or link that was pasted replaces what was there.
        let added = text.hasPrefix(old) ? String(text.dropFirst(old.count)) : text
        let pasted = code(in: added) ?? ""
        return String((pasted.count >= codeLength ? pasted : code(in: text) ?? "").prefix(codeLength))
    }

    /// Why nobody can move in: the apartment is full, or there is none for the
    /// code. The names are what the server calls it.
    public enum Refusal: String, Error { case full, missing }
}

/// Moving in, and letting others do so.
extension Session {
    /// Creates an apartment with the user as the first person in it.
    public func createApartment(name: String, roles: [Role]) async throws {
        struct Wishes: Encodable { let name: String, week: Int, roles: [RoleRecord] }
        struct Answer: Decodable { let id: String }
        let data = try await call("wgs", Wishes(name: name, week: Week().number, roles: roles.map(RoleRecord.init)))
        moved(to: try JSONDecoder().decode(Answer.self, from: data).id)
    }

    /// The same for all flatmates, until `renew` replaces it or nobody has asked
    /// for it for a week. Throws an `Invite.Refusal`, like the next two.
    public func invite(renew: Bool = false) async throws -> Invite {
        struct Wishes: Encodable { let renew: Bool }
        struct Answer: Decodable { let code: String, expires: String }
        let answer: Answer = try await askAboutInvite("invite", Wishes(renew: renew))
        return Invite(
            code: answer.code,
            link: server.url.appending(path: "join").appending(path: answer.code),
            expires: try Date(serverTime: answer.expires))
    }

    /// The name of the apartment that `code` is for.
    public func apartment(for code: String) async throws -> String {
        struct Answer: Decodable { let name: String }
        let answer: Answer = try await askAboutInvite("invited", ["code": code])
        return answer.name
    }

    public func join(with code: String) async throws {
        struct Answer: Decodable { let id: String }
        let answer: Answer = try await askAboutInvite("join", ["code": code])
        moved(to: answer.id)
    }

    private func askAboutInvite<Answer: Decodable>(
        _ function: String, _ body: some Encodable & Sendable
    ) async throws -> Answer {
        do {
            return try JSONDecoder().decode(Answer.self, from: try await call(function, body))
        } catch let error as ServerError {
            throw error.result.flatMap(Invite.Refusal.init) ?? error
        }
    }
}
