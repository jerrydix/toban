import Foundation
import Observation

public struct Account: Codable, Equatable, Sendable {
    public let id: String
    public let name: String

    /// The apartment they live in.
    public var wgID: String? { wg.isEmpty ? nil : wg }
    fileprivate var wg: String
}

/// Somebody else who can vouch for a user, like Google. `id` is what the server
/// calls it, `name` is for people.
public struct Provider: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
}

/// Who is signed in on this phone, and which apartment they live in.
///
/// Kept on the phone, so the app opens on the right page without asking the
/// server first.
@MainActor
@Observable
public final class Session {
    /// Nil while nobody is signed in.
    public private(set) var account: Account?

    @ObservationIgnored public let server: Server
    @ObservationIgnored private let vault: any Storage

    /// The copy of the user's apartment, which goes when they do.
    @ObservationIgnored let copy: any Storage

    private struct Pass: Codable {
        let token: String
        let record: Account
    }

    public init(server: Server, vault: any Storage, copy: any Storage) {
        self.server = server
        self.vault = vault
        self.copy = copy
        if let data = vault.read(), let pass = try? JSONDecoder().decode(Pass.self, from: data),
            Self.end(of: pass.token) > .now
        {
            server.token = pass.token
            account = pass.record
        }
    }

    // MARK: Signing in and out

    public func signIn(email: String, password: String) async throws {
        try await enter("auth-with-password", ["identity": email, "password": password])
    }

    /// Creates an account and signs in with it. The server fills in a missing
    /// name from the email address.
    public func signUp(name: String, email: String, password: String) async throws {
        try await server.send(
            "POST", "api/collections/users/records",
            body: ["name": name, "email": email, "password": password, "passwordConfirm": password])
        try await signIn(email: email, password: password)
    }

    public func requestPasswordReset(email: String) async throws {
        try await server.send(
            "POST", "api/collections/users/request-password-reset", body: ["email": email])
    }

    private struct Method: Decodable {
        let name: String, displayName: String, state: String, authURL: URL, codeVerifier: String
    }

    private func methods() async throws -> [Method] {
        struct Answer: Decodable {
            struct OAuth2: Decodable { let providers: [Method] }
            let oauth2: OAuth2
        }
        let answer: Answer = try await server.get("api/collections/users/auth-methods")
        return answer.oauth2.providers
    }

    /// The providers that are switched on, in the server's order.
    public func providers() async throws -> [Provider] {
        try await methods().map { Provider(id: $0.name, name: $0.displayName) }
    }

    /// Where the server sends people back to. Also in pocketbase/pb_hooks and,
    /// for Android, in AndroidManifest.xml.
    public static let returnScheme = "com.jeremydix.chores"

    /// Signs in with `provider`. `visit` shows its page to the user and returns
    /// the address they come back with. Throws a `CancellationError` when they
    /// change their mind.
    public func signIn(with provider: Provider, visit: (URL) async throws -> URL) async throws {
        guard let method = try await methods().first(where: { $0.name == provider.id }) else {
            throw SignInRefused()
        }
        // Entered at every provider as the place to send people back to.
        let returnURL = server.url.appending(path: "api/toban/signed-in").absoluteString
        // The server reads the start of this to know where to send the answer.
        let state = "app-\(method.state)"
        var page = URLComponents(url: method.authURL, resolvingAgainstBaseURL: false)!
        var query = (page.queryItems ?? []).filter { !["redirect_uri", "state"].contains($0.name) }
        query += [.init(name: "redirect_uri", value: returnURL), .init(name: "state", value: state)]
        // Otherwise they pick whoever is signed in to the browser without
        // asking, and nobody else could use the app on a shared phone.
        if ["google", "github"].contains(provider.id) {
            query.append(.init(name: "prompt", value: "select_account"))
        }
        page.queryItems = query

        let address = try await visit(page.url!)
        let answer = URLComponents(url: address, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? { answer.first { $0.name == name }?.value }
        // Without this a prepared link could sign somebody in to an account
        // that is not theirs.
        guard value("state") == state else { throw SignInRefused() }
        if value("error") == "access_denied" { throw CancellationError() }
        guard let code = value("code") else { throw SignInRefused() }
        try await enter("auth-with-oauth2", [
            "provider": provider.id, "code": code, "codeVerifier": method.codeVerifier,
            "redirectURL": returnURL,
        ])
    }

    private func enter(_ way: String, _ proof: [String: String]) async throws {
        let data = try await server.send("POST", "api/collections/users/\(way)", body: proof)
        keep(try JSONDecoder().decode(Pass.self, from: data))
    }

    public func signOut() {
        vault.write(nil)
        copy.write(nil)
        server.token = nil
        account = nil
    }

    // MARK: Staying up to date

    /// Extends the session, which otherwise ends a year after signing in. Signs
    /// out when the server no longer accepts it, for example because the account
    /// is gone or its password was changed.
    public func renew() async {
        guard let token = server.token else { return }
        do {
            let data = try await server.send("POST", "api/collections/users/auth-refresh")
            // Not if they have signed out in the meantime.
            if server.token == token { keep(try JSONDecoder().decode(Pass.self, from: data)) }
        } catch let error as ServerError where error.status == 401 && error.isGenuine {
            if server.token == token { signOut() }
        } catch {}  // Without a connection, what is on the phone stays valid.
    }

    /// Keeps `account` up to date with what happens on other devices, until the
    /// task is cancelled.
    public func follow() async {
        guard let id = account?.id else { return }
        for await _ in server.live.changes(of: "users/\(id)") {
            try? await refresh()
        }
    }

    func refresh() async throws {
        guard let id = account?.id else { return }
        let current: Account = try await server.get("api/collections/users/records/\(id)")
        update(current)
    }

    /// Notes a move the server has just confirmed, without waiting for it to
    /// come back as a live change.
    func moved(to wgID: String?) {
        guard var account else { return }
        account.wg = wgID ?? ""
        update(account)
    }

    private func update(_ record: Account) {
        // The answer may be for somebody who has signed out by now.
        guard let token = server.token, record.id == account?.id, record != account else { return }
        keep(Pass(token: token, record: record))
    }

    private func keep(_ pass: Pass) {
        vault.write(try? JSONEncoder().encode(pass))
        server.token = pass.token
        account = pass.record
    }

    /// When the server stops accepting `token`.
    private static func end(of token: String) -> Date {
        struct Claims: Decodable { let exp: Double }
        let parts = token.split(separator: ".")
        guard parts.count == 3 else { return .distantPast }
        var text = String(parts[1]).replacing("-", with: "+").replacing("_", with: "/")
        text += String(repeating: "=", count: (4 - text.count % 4) % 4)
        guard let data = Data(base64Encoded: text),
            let claims = try? JSONDecoder().decode(Claims.self, from: data)
        else { return .distantPast }
        return Date(timeIntervalSince1970: claims.exp)
    }

    // MARK: The server's functions

    /// Calls a function in pocketbase/pb_hooks. It knows who is asking.
    func call(_ function: String, _ body: any Encodable = [String: String]()) async throws -> Data {
        do {
            return try await server.send("POST", "api/toban/\(function)", body: body)
        } catch let error as ServerError where ["no_wg", "already_in_wg"].contains(error.result) {
            // This phone is wrong about where the user lives. Put that right,
            // and the app shows the page that fits.
            try? await refresh()
            throw error
        }
    }
}

/// The provider did not vouch for the user, or nobody here asked it to.
struct SignInRefused: Error {}

/// Why signing in or signing up did not work.
public enum SignInProblem: Sendable {
    case noConnection, wrongLogin, emailTaken, emailInvalid, passwordShort, somethingWrong

    public init(_ error: any Error) {
        self = .somethingWrong
        if isUnreachable(error) {
            self = .noConnection
        } else if let error = error as? ServerError, !error.path.hasSuffix("/auth-with-oauth2") {
            // (There is no form to correct after signing in with a provider.)
            switch (error.fields["email"], error.fields["password"], error.fields["identity"]) {
            case ("validation_not_unique", _, _): self = .emailTaken
            case (.some, _, _): self = .emailInvalid
            case (_, "validation_min_text_constraint", _): self = .passwordShort
            case (_, .some, _), (_, _, .some): self = .wrongLogin
            // The one case where the server deliberately does not say more.
            default: if error.fields.isEmpty, error.status == 400 { self = .wrongLogin }
            }
        }
    }
}
