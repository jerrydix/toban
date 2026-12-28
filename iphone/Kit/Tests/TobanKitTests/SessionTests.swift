import Foundation
import Testing

@testable import TobanKit

@MainActor
struct SessionTests {
    private func problem(_ work: () async throws -> Void) async -> SignInProblem? {
        do { try await work() } catch { return SignInProblem(error) }
        return nil
    }

    @Test func signUpAndOpenTheAppAgain() async throws {
        let server = try await TestServer.shared.value
        let vault = MemoryStorage()
        let session = try await server.person("Ann", vault: vault)
        #expect(session.account?.name == "Ann")
        #expect(session.account?.wgID == nil)

        let again = server.phone(vault: vault)
        #expect(again.account == session.account)
        await again.renew()
        #expect(again.account == session.account)

        again.signOut()
        #expect(again.account == nil)
        #expect(server.phone(vault: vault).account == nil)
    }

    @Test func whatIsWrongWithTheForm() async throws {
        let server = try await TestServer.shared.value
        let session = server.phone()
        let email = "\(UUID().uuidString.lowercased())@example.com"
        try await server.phone().signUp(name: "", email: email, password: password)

        #expect(await problem { try await session.signIn(email: email, password: "wrong") } == .wrongLogin)
        #expect(await problem { try await session.signIn(email: "", password: "") } == .wrongLogin)
        #expect(await problem { try await session.signUp(name: "A", email: email, password: password) } == .emailTaken)
        #expect(await problem { try await session.signUp(name: "A", email: "a@b", password: password) } == .emailInvalid)
        #expect(
            await problem { try await session.signUp(name: "A", email: "new@example.com", password: "short") }
                == .passwordShort)
        #expect(session.account == nil)
        // Without a name it is the start of the address.
        try await session.signIn(email: email, password: password)
        #expect(session.account?.name == email.components(separatedBy: "@")[0])
    }

    @Test func nobodyThere() async throws {
        let session = Session(
            server: Server(url: URL(string: "http://127.0.0.1:9")!), vault: MemoryStorage(), copy: MemoryStorage())
        #expect(await problem { try await session.signIn(email: "a", password: "b") } == .noConnection)
        #expect(SignInProblem(ServerError(status: 502, path: "", data: Data("<html>".utf8))) == .noConnection)
    }

    @Test func anAccountThatIsGone() async throws {
        let server = try await TestServer.shared.value
        let session = try await server.person("Ann")
        try await server.admin().send("DELETE", "api/collections/users/records/\(session.account!.id)")
        await session.renew()
        #expect(session.account == nil)
    }

    @Test func movingOnAnotherPhoneShowsHere() async throws {
        let server = try await TestServer.shared.value
        let session = try await server.person("Ann")
        let email = try await emailOf(session, server)
        let following = Task { await session.follow() }
        defer { following.cancel() }

        let other = server.phone()
        try await other.signIn(email: email, password: password)
        _ = try await other.create()
        try await until("the new apartment") { session.account?.wgID == other.account?.wgID }
        try await other.home().leave()
        try await until("no apartment") { session.account?.wgID == nil }
    }

    private func emailOf(_ session: Session, _ server: TestServer) async throws -> String {
        struct User: Decodable { let email: String }
        let user: User = try await server.admin().get("api/collections/users/records/\(session.account!.id)")
        return user.email
    }

    @Test func signInWithAProvider() async throws {
        let server = try await TestServer()
        let provider = try await TestProvider(for: server)
        let session = server.phone()
        let offered = try await session.providers()
        #expect(offered == [Provider(id: "oidc", name: "House login")])

        // Changing one's mind is not an error.
        await #expect(throws: CancellationError.self) {
            try await session.signIn(with: offered[0], visit: provider.visit)
        }
        provider.person = "Pat"
        // An answer to somebody else's question.
        await #expect(throws: SignInRefused.self) {
            try await session.signIn(with: offered[0]) { page in
                _ = try await provider.visit(page)
                return URL(string: "com.jeremydix.chores://signed-in?code=x&state=app-other")!
            }
        }
        #expect(session.account == nil)

        try await session.signIn(with: offered[0]) { page in
            let address = try await provider.visit(page)
            #expect(address.scheme == Session.returnScheme)
            return address
        }
        #expect(session.account?.name == "Pat")
        #expect(provider.asked["old"] == "1")
        #expect(provider.asked["prompt"] == nil)
    }
}
