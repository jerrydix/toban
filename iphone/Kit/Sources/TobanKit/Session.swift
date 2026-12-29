import Foundation
import Observation

public struct Account: Codable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let email: String

    /// Whether there is a password to change. Whoever came through Google or
    /// the like has none.
    public let hasPassword: Bool

    /// Whether signing in takes a code from an authenticator app as well.
    public fileprivate(set) var hasCodes: Bool

    /// What the server calls the file. A new picture has a new name.
    fileprivate let picture: String

    /// The apartment they live in.
    public var wgID: String? { wg.isEmpty ? nil : wg }
    fileprivate var wg: String

    public init(from decoder: any Decoder) throws {
        let record = try decoder.container(keyedBy: CodingKeys.self)
        id = try record.decode(String.self, forKey: .id)
        name = try record.decode(String.self, forKey: .name)
        wg = try record.decode(String.self, forKey: .wg)
        // Not there yet in what older versions have left on the phone. That must
        // not sign anybody out.
        email = try record.decodeIfPresent(String.self, forKey: .email) ?? ""
        hasPassword = try record.decodeIfPresent(Bool.self, forKey: .hasPassword) ?? false
        hasCodes = try record.decodeIfPresent(Bool.self, forKey: .hasCodes) ?? false
        picture = try record.decodeIfPresent(String.self, forKey: .picture) ?? ""
    }
}

/// Somebody else who can vouch for a user, like Google. `id` is what the server
/// calls it, `name` is for people.
public struct Provider: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
}

/// Something on a device that signs the user in once they have unlocked it.
public struct Passkey: Identifiable, Equatable, Sendable, Decodable {
    public let id: String

    /// Where it is kept, like "Apple Passwords". Empty if that is unknown.
    public let name: String
    public let created: Date

    private enum CodingKeys: CodingKey { case id, name, created }

    public init(from decoder: any Decoder) throws {
        let record = try decoder.container(keyedBy: CodingKeys.self)
        id = try record.decode(String.self, forKey: .id)
        name = try record.decode(String.self, forKey: .name)
        created = try Date(serverTime: record.decode(String.self, forKey: .created))
    }
}

extension Date {
    /// Reads how the server writes a time.
    init(serverTime text: String) throws {
        try self.init(
            text,
            strategy: .iso8601.year().month().day().dateTimeSeparator(.space).time(includingFractionalSeconds: true))
    }
}

/// The password was right, or a provider has vouched for the user, but the
/// server wants to see a code as well: `Session.enter(code:after:)`.
public struct CodeNeeded: Error {
    let id: String
}

/// What an authenticator app needs to know: as text, or as an address that opens
/// one.
public struct CodeSetup: Sendable {
    public let secret: String
    public let address: URL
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

    /// The user's picture, if they have chosen one.
    public var picture: Data? { shown?.data }

    /// The code of the invite that the app was opened with, for as long as it has
    /// not been used.
    public var openedInvite: String?

    /// The picture on this phone, which can be an older one than `account` says
    /// until the new one has arrived.
    private var shown: Picture?

    @ObservationIgnored public let server: Server
    @ObservationIgnored private let vault: any Storage

    /// The copies of the user's apartment and picture, which go when they do.
    @ObservationIgnored let copy: any Storage
    @ObservationIgnored private let pictureCopy: any Storage

    private struct Pass: Codable {
        let token: String
        let record: Account
    }

    private struct Picture: Codable {
        let file: String
        let data: Data
    }

    public init(server: Server, vault: any Storage, copy: any Storage, picture: any Storage) {
        self.server = server
        self.vault = vault
        self.copy = copy
        pictureCopy = picture
        if let data = vault.read(), let pass = try? JSONDecoder().decode(Pass.self, from: data),
            Self.end(of: pass.token) > .now
        {
            server.token = pass.token
            account = pass.record
            shown = picture.read().flatMap { try? JSONDecoder().decode(Picture.self, from: $0) }
        }
        // Finds out whether the session is really over, and ends it here too.
        server.tokenRefused = { [weak self] in Task { await self?.renew() } }
    }

    // MARK: Signing in and out

    public func signIn(email: String, password: String) async throws {
        // Anonymous: after a new password the server turns down anything that
        // comes with the old token, even this.
        try await enter(
            "api/collections/users/auth-with-password", ["identity": email, "password": password], isAnonymous: true)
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
    ///
    /// If somebody is signed in, this links the provider to their account, and
    /// they can use either from then on.
    public func signIn(with provider: Provider, visit: (URL) async throws -> URL) async throws {
        let user = account?.id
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
        // Nor may it end up in another account than the one it was meant for.
        guard let code = value("code"), account?.id == user else { throw SignInRefused() }
        try await enter("api/collections/users/auth-with-oauth2", [
            "provider": provider.id, "code": code, "codeVerifier": method.codeVerifier,
            "redirectURL": returnURL,
        ])
    }

    private func enter(_ way: String, _ proof: any Encodable, isAnonymous: Bool = false) async throws {
        do {
            let data = try await server.send("POST", way, body: proof, isAnonymous: isAnonymous)
            keep(try JSONDecoder().decode(Pass.self, from: data))
        } catch let error as ServerError {
            guard error.status == 401, let id = error.mfaID else { throw error }
            throw CodeNeeded(id: id)
        }
    }

    /// Finishes signing in with a code from the authenticator app, or a recovery
    /// code.
    public func enter(code: String, after first: CodeNeeded) async throws {
        try await enter("api/toban/codes/sign-in", ["mfaId": first.id, "code": code])
    }

    // MARK: Passkeys

    // They belong to the server's website. An app may only use them itself with
    // an entitlement (Associated Domains) from Apple's paid program, so `visit`
    // shows a page of the website, web/passkey.html, like that of a provider.

    /// Signs in with a passkey, which also says whose it is. Throws a
    /// `CancellationError` when they change their mind, like the next two.
    public func signInWithPasskey(visit: (URL) async throws -> URL) async throws {
        try await enter("api/toban/passkeys/sign-in", passkey("use", for: "sign-in", visit: visit))
    }

    /// Creates an account that has a passkey instead of a password.
    public func signUpWithPasskey(name: String, email: String, visit: (URL) async throws -> URL) async throws {
        try await enter(
            "api/toban/passkeys/sign-up",
            passkey("create", for: "sign-up", ["name": name, "email": email], visit: visit))
    }

    public func addPasskey(visit: (URL) async throws -> URL) async throws {
        _ = try await call("passkeys/add", passkey("create", for: "add", visit: visit))
    }

    private func passkey(
        _ action: String, for goal: String, _ body: [String: String] = [:], visit: (URL) async throws -> URL
    ) async throws -> PasskeyAnswer {
        let options = try JSONSerialization.jsonObject(with: await call("passkeys/ask-to-\(goal)", body))
        let state = "app-\(UUID().uuidString)"
        let question = try JSONSerialization.data(withJSONObject: ["state": state, action: options])
        var page = URLComponents(url: server.url.appending(path: "passkey.html"), resolvingAgainstBaseURL: false)!
        page.fragment = question.base64EncodedString()
            .replacing("+", with: "-").replacing("/", with: "_").replacing("=", with: "")

        let address = try await visit(page.url!)
        let answer = URLComponents(url: address, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? { answer.first { $0.name == name }?.value }
        // Without this a prepared link could sign somebody in to an account
        // that is not theirs.
        guard value("state") == state else { throw SignInRefused() }
        if let error = value("error") {
            throw error == "cancelled" ? CancellationError() : PasskeyRefused(reason: error)
        }
        return try JSONDecoder().decode(PasskeyAnswer.self, from: Data((value("answer") ?? "").utf8))
    }

    /// Those of the user, the oldest first.
    public func passkeys() async throws -> [Passkey] {
        try await server.records("passkeys", sort: "created")
    }

    public func remove(_ passkey: Passkey) async throws {
        try await server.send("DELETE", "api/collections/passkeys/records/\(passkey.id)")
    }

    public func signOut() {
        vault.write(nil)
        copy.write(nil)
        show(nil)
        server.token = nil
        account = nil
    }

    // MARK: The user's own account

    /// Flatmates see the new name as well.
    public func rename(to name: String) async throws {
        try await edit(["name": name])
    }

    /// Changes the picture to `jpeg`, or removes it.
    public func setPicture(_ jpeg: Data?) async throws {
        guard let account else { return }
        guard let jpeg else {
            try await edit(["picture": String?.none])
            return show(nil)
        }
        let answer = try await server.upload(jpeg, as: "picture", to: "users", account.id)
        let record = try JSONDecoder().decode(Account.self, from: answer)
        guard record.id == self.account?.id else { return }
        show(Picture(file: record.picture, data: jpeg))
        update(record)
    }

    /// The time in which this phone's token is no longer valid, but a new one is
    /// on its way.
    @ObservationIgnored private var isChangingPassword = false

    /// Signs out all other devices, as they only know the old password.
    public func changePassword(from old: String, to new: String) async throws {
        isChangingPassword = true
        defer { isChangingPassword = false }
        try await enter("api/toban/password", ["oldPassword": old, "password": new])
        server.live.refresh()
    }

    /// Gets a new secret for an authenticator app. Nothing changes before
    /// `confirmCodes`.
    public func startCodes() async throws -> CodeSetup {
        struct Answer: Decodable { let secret: String, uri: URL }
        let answer = try JSONDecoder().decode(Answer.self, from: await call("codes/start"))
        return CodeSetup(secret: answer.secret, address: answer.uri)
    }

    /// Has the server ask for codes from now on, as `code` shows that the app is
    /// set up. Returns the recovery codes, which cannot be seen again.
    public func confirmCodes(_ code: String) async throws -> [String] {
        struct Answer: Decodable { let recovery: [String] }
        let answer = try JSONDecoder().decode(Answer.self, from: await call("codes/confirm", ["code": code]))
        note { $0.hasCodes = true }
        return answer.recovery
    }

    public func stopCodes(_ code: String) async throws {
        _ = try await call("codes/stop", ["code": code])
        note { $0.hasCodes = false }
    }

    private struct Link: Decodable { let id: String, provider: String }

    private func links() async throws -> [Link] {
        guard let account else { return [] }
        return try await server.records("_externalAuths", filter: "recordRef = \"\(account.id)\"")
    }

    /// The ids of the providers the user can sign in with.
    public func linkedProviders() async throws -> Set<String> {
        Set(try await links().map(\.provider))
    }

    public func unlink(_ provider: Provider) async throws {
        for link in try await links() where link.provider == provider.id {
            try await server.send("DELETE", "api/collections/_externalAuths/records/\(link.id)")
        }
    }

    private func edit(_ changes: any Encodable) async throws {
        guard let account else { return }
        let answer = try await server.update("users", account.id, changes)
        update(try JSONDecoder().decode(Account.self, from: answer))
    }

    /// Gets the picture that `account` names, unless it is here already. Without
    /// a connection the old one stays until the next try.
    private func loadPicture() async {
        guard let account, account.picture != shown?.file ?? "" else { return }
        guard !account.picture.isEmpty else { return show(nil) }
        struct Key: Decodable { let token: String }
        do {
            // Nobody else gets to see it, so opening the file takes a key.
            let key = try JSONDecoder().decode(
                Key.self, from: await server.send("POST", "api/files/token"))
            let data = try await server.send(
                "GET", "api/files/users/\(account.id)/\(account.picture)",
                query: [URLQueryItem(name: "token", value: key.token)])
            // They may have signed out or chosen another one in the meantime.
            guard self.account?.id == account.id, self.account?.picture == account.picture else { return }
            show(Picture(file: account.picture, data: data))
        } catch {}
    }

    private func show(_ picture: Picture?) {
        pictureCopy.write(picture.flatMap { try? JSONEncoder().encode($0) })
        shown = picture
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
            if server.token == token, !isChangingPassword { signOut() }
        } catch {}  // Without a connection, what is on the phone stays valid.
    }

    /// Keeps `account` up to date with what happens on other devices, until the
    /// task is cancelled.
    public func follow() async {
        guard let id = account?.id else { return }
        for await _ in server.live.changes(of: "users/\(id)") {
            try? await refresh()
            await loadPicture()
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
        note { $0.wg = wgID ?? "" }
    }

    private func note(_ change: (inout Account) -> Void) {
        guard var account else { return }
        change(&account)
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

/// What the browser says about a passkey, for the server to check.
private struct PasskeyAnswer: Codable {
    let id: String, rawId: String, type: String, response: [String: String]
}

/// The browser did not create or use a passkey. `reason` is an `error` from
/// web/passkey.js.
struct PasskeyRefused: Error {
    let reason: String
}

/// Why signing in, or changing how to, did not work.
public enum SignInProblem: Sendable {
    case noConnection, wrongLogin, wrongPassword, emailTaken, emailInvalid, passwordShort
    case linkedElsewhere, unknownPasskey, hasPasskey, noPasskeys
    case wrongCode, tooManyCodes, tooLate, somethingWrong

    public init(_ error: any Error) {
        self = .somethingWrong
        if isUnreachable(error) {
            self = .noConnection
        } else if let error = error as? PasskeyRefused {
            switch error.reason {
            case "exists": self = .hasPasskey
            case "unsupported": self = .noPasskeys
            default: break
            }
        } else if let result = (error as? ServerError)?.result {
            switch result {
            case "linked_elsewhere": self = .linkedElsewhere
            case "unknown_passkey": self = .unknownPasskey
            case "wrong_code": self = .wrongCode
            case "too_many_codes": self = .tooManyCodes
            case "sign_in_again": self = .tooLate
            default: break
            }
        } else if (error as? ServerError)?.fields["oldPassword"] != nil {
            self = .wrongPassword
        } else if let error = error as? ServerError, !error.path.hasSuffix("/auth-with-oauth2") {
            // (There is no form to correct after signing in with a provider.)
            switch (error.fields["email"], error.fields["password"], error.fields["identity"]) {
            case ("validation_not_unique", _, _): self = .emailTaken
            case (.some, _, _): self = .emailInvalid
            case (_, "validation_min_text_constraint", _): self = .passwordShort
            case (_, .some, _), (_, _, .some): self = .wrongLogin
            // The one case where the server deliberately does not say more.
            default:
                if error.fields.isEmpty, error.status == 400, error.path.hasSuffix("/auth-with-password") {
                    self = .wrongLogin
                }
            }
        }
    }
}
