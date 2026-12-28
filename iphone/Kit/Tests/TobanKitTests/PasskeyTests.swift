import CryptoKit
import Foundation
import Testing

@testable import TobanKit

/// Passkeys, and codes from an authenticator app. What the server refuses is in
/// pocketbase/tests/passkeys.test.mjs.
@MainActor
struct PasskeyTests {
    private func problem(_ work: () async throws -> Void) async -> SignInProblem? {
        do { try await work() } catch { return SignInProblem(error) }
        return nil
    }

    private func address() -> String { "\(UUID().uuidString.lowercased())@example.com" }

    /// Has the server forget which code was used last, instead of waiting for
    /// the next one.
    private func nextCode(for session: Session, on server: TestServer) async throws {
        struct Codes: Decodable { let id: String }
        let admin = try await server.admin()
        let codes: [Codes] = try await admin.records("codes", filter: "user = \"\(session.account!.id)\"")
        try await admin.update("codes", try #require(codes.first).id, ["step": 0])
    }

    @Test func anAccountWithAPasskeyInsteadOfAPassword() async throws {
        let server = try await TestServer.shared.value
        let (device, session, email) = (TestDevice(), server.phone(), address())
        try await session.signUpWithPasskey(name: "Pat", email: email, visit: device.visit)
        let account = try #require(session.account)
        #expect((account.name, account.email) == ("Pat", email))
        #expect(!account.hasPassword && !account.hasCodes)
        let passkey = try #require(try await session.passkeys().first)
        #expect(passkey.name.isEmpty)
        #expect(abs(passkey.created.timeIntervalSinceNow) < 60)

        let again = server.phone()
        try await again.signInWithPasskey(visit: device.visit)
        #expect(again.account?.id == account.id)

        let taken = await problem {
            try await server.phone().signUpWithPasskey(name: "", email: email) { _ in
                Issue.record("There must not be a passkey for this")
                throw CancellationError()
            }
        }
        #expect(taken == .emailTaken)
    }

    @Test func addAndRemove() async throws {
        let server = try await TestServer.shared.value
        let (device, session) = (TestDevice(), try await server.person("Ann"))
        try await session.addPasskey(visit: device.visit)
        #expect(await problem { try await session.addPasskey(visit: device.visit) } == .hasPasskey)
        let passkeys = try await session.passkeys()
        #expect(passkeys.count == 1)
        try await session.remove(passkeys[0])
        #expect(try await session.passkeys().isEmpty)
        #expect(await problem { try await server.phone().signInWithPasskey(visit: device.visit) } == .unknownPasskey)
    }

    @Test func aPasskeyThatDoesNotWork() async throws {
        let server = try await TestServer.shared.value
        let session = server.phone()
        for (error, expected) in [("unsupported", SignInProblem.noPasskeys), ("SecurityError", .somethingWrong)] {
            let found = await problem { try await session.signInWithPasskey { TestDevice.answer(to: $0, error: error) } }
            #expect(found == expected)
        }
        await #expect(throws: CancellationError.self) {
            try await session.signInWithPasskey { TestDevice.answer(to: $0, error: "cancelled") }
        }
        // An answer that nobody here has asked for.
        await #expect(throws: SignInRefused.self) {
            try await session.signInWithPasskey { _ in URL(string: "com.jeremydix.chores://signed-in?state=app-1&answer=%7B%7D")! }
        }
        #expect(session.account == nil)
    }

    @Test func codesAsASecondStep() async throws {
        let server = try await TestServer.shared.value
        let (device, session) = (TestDevice(), try await server.person("Ann"))
        let email = try #require(session.account?.email)
        let setup = try await session.startCodes()
        #expect(setup.address.absoluteString.hasPrefix("otpauth://totp/toban:"))
        #expect(await problem { _ = try await session.confirmCodes("000000") } == .wrongCode)
        #expect(session.account?.hasCodes == false)
        let recovery = try await session.confirmCodes(TestDevice.code(for: setup.secret))
        #expect(recovery.count == 8)
        #expect(session.account?.hasCodes == true)
        try await nextCode(for: session, on: server)

        /// The first half of signing in on another phone.
        func start(_ phone: Session, password: String = password) async throws -> CodeNeeded {
            try await #require(throws: CodeNeeded.self) { try await phone.signIn(email: email, password: password) }
        }
        let other = server.phone()
        let first = try await start(other)
        #expect(other.account == nil)
        #expect(await problem { try await other.enter(code: "12", after: first) } == .wrongCode)
        try await other.enter(code: TestDevice.code(for: setup.secret), after: first)
        #expect(other.account?.id == session.account?.id)
        #expect(await problem { try await other.enter(code: recovery[0], after: first) } == .tooLate)
        try await other.enter(code: recovery[0], after: start(other))

        // Not after a passkey, and a new password changes nothing about them.
        try await session.addPasskey(visit: device.visit)
        try await server.phone().signInWithPasskey(visit: device.visit)
        try await session.changePassword(from: password, to: "another-one")
        #expect(session.account?.hasCodes == true)
        _ = try await start(server.phone(), password: "another-one")

        #expect(await problem { try await session.stopCodes("12") } == .wrongCode)
        try await session.stopCodes(recovery[1])
        #expect(session.account?.hasCodes == false)
        try await server.phone().signIn(email: email, password: "another-one")
    }

    @Test func whatIsWrongWithACode() {
        func problem(_ result: String, _ status: Int) -> SignInProblem {
            SignInProblem(ServerError(status: status, path: "", data: Data(#"{"result":"\#(result)"}"#.utf8)))
        }
        #expect(problem("too_many_codes", 429) == .tooManyCodes)
        #expect(problem("something_new", 400) == .somethingWrong)
    }
}

/// A phone with passkeys and an authenticator app, together with the browser on
/// it and web/passkey.html.
@MainActor
final class TestDevice {
    private var passkeys: [(id: Data, key: P256.Signing.PrivateKey, user: Data)] = []

    func visit(_ page: URL) async throws -> URL {
        #expect(page.path() == "/passkey.html")
        let question = Self.question(in: page)
        let origin = "http://localhost:\(page.port!)"
        // PRESENT, UNLOCKED and, for a new one, HAS_KEY.
        func device(_ flags: UInt8) -> Data {
            Data(SHA256.hash(data: Data("localhost".utf8))) + [flags, 0, 0, 0, 0]
        }
        func client(_ type: String, _ options: [String: Any]) throws -> Data {
            try JSONSerialization.data(withJSONObject: [
                "type": type, "challenge": options["challenge"]!, "origin": origin, "crossOrigin": false,
            ])
        }
        func answer(_ id: Data, _ response: [String: Data]) -> URL {
            Self.answer(to: page, [
                "id": id.base64URL, "rawId": id.base64URL, "type": "public-key",
                "response": response.mapValues(\.base64URL),
            ])
        }
        if let options = question["create"] as? [String: Any] {
            let known = (options["excludeCredentials"] as? [[String: String]] ?? []).map { $0["id"] }
            guard !passkeys.contains(where: { known.contains($0.id.base64URL) }) else {
                return Self.answer(to: page, error: "exists")
            }
            let user = Data(base64URL: (options["user"] as! [String: String])["id"]!)
            let id = Data((0..<16).map { _ in UInt8.random(in: 0...255) })
            let key = P256.Signing.PrivateKey()
            passkeys.append((id, key, user))
            // The key and what is around it, as devices write them (CBOR).
            let point = key.publicKey.rawRepresentation
            var new = device(69)
            for part in [
                Data(count: 16), Data([0, 16]), id, Data([0xa5, 1, 2, 3, 0x26, 0x20, 1, 0x21, 0x58, 32]),
                point.prefix(32), Data([0x22, 0x58, 32]), point.suffix(32),
            ] { new += part }
            func text(_ text: String) -> Data { Data([0x60 + UInt8(text.count)]) + Data(text.utf8) }
            var object = Data([0xa3])
            for part in [
                text("fmt"), text("none"), text("attStmt"), Data([0xa0]), text("authData"),
                Data([0x58, UInt8(new.count)]), new,
            ] { object += part }
            return answer(id, ["clientDataJSON": try client("webauthn.create", options), "attestationObject": object])
        }
        let data = try client("webauthn.get", question["use"] as! [String: Any])
        let (id, key, user) = try #require(passkeys.last)
        let signature = try key.signature(for: device(5) + Data(SHA256.hash(data: data)))
        return answer(id, [
            "clientDataJSON": data, "authenticatorData": device(5), "signature": signature.derRepresentation,
            "userHandle": user,
        ])
    }

    private static func question(in page: URL) -> [String: Any] {
        let data = Data(base64URL: page.fragment() ?? "")
        return try! JSONSerialization.jsonObject(with: data) as! [String: Any]
    }

    static func answer(to page: URL, error: String) -> URL { answer(to: page, "error", error) }

    private static func answer(to page: URL, _ answer: [String: Any]) -> URL {
        Self.answer(to: page, "answer", String(decoding: try! JSONSerialization.data(withJSONObject: answer), as: UTF8.self))
    }

    private static func answer(to page: URL, _ name: String, _ value: String) -> URL {
        var address = URLComponents(string: "\(Session.returnScheme)://signed-in")!
        address.queryItems = [
            .init(name: "state", value: question(in: page)["state"] as? String), .init(name: name, value: value),
        ]
        return address.url!
    }

    /// What an authenticator app shows right now (RFC 6238).
    static func code(for secret: String) -> String {
        let letters = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ234567")
        let bits = secret.flatMap { letter in
            (0..<5).reversed().map { UInt8(letters.firstIndex(of: letter)! >> $0 & 1) }
        }
        let key = stride(from: 0, to: bits.count / 8 * 8, by: 8).map { bits[$0..<$0 + 8].reduce(0) { $0 << 1 | $1 } }
        let step = withUnsafeBytes(of: UInt64(Date.now.timeIntervalSince1970 / 30).bigEndian) { Data($0) }
        let hash = Array(HMAC<Insecure.SHA1>.authenticationCode(for: step, using: SymmetricKey(data: key)))
        let start = Int(hash[19] & 15)
        let number = hash[start..<start + 4].reduce(0) { $0 << 8 | Int($1) } & 0x7fff_ffff
        return String(format: "%06d", number % 1_000_000)
    }
}

extension Data {
    fileprivate var base64URL: String {
        base64EncodedString().replacing("+", with: "-").replacing("/", with: "_").replacing("=", with: "")
    }

    fileprivate init(base64URL: String) {
        let text = base64URL.replacing("-", with: "+").replacing("_", with: "/")
        self.init(base64Encoded: text + String(repeating: "=", count: (4 - text.count % 4) % 4))!
    }
}
