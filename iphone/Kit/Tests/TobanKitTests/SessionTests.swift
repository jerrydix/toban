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
            server: Server(url: URL(string: "http://127.0.0.1:9")!), vault: MemoryStorage(), copy: MemoryStorage(),
            picture: MemoryStorage())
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
        let email = session.account!.email
        let following = Task { await session.follow() }
        defer { following.cancel() }

        let other = server.phone()
        try await other.signIn(email: email, password: password)
        _ = try await other.create()
        try await until("the new apartment") { session.account?.wgID == other.account?.wgID }
        try await other.home().leave()
        try await until("no apartment") { session.account?.wgID == nil }
    }

    @Test func whatAnOlderVersionLeftBehindStillSignsIn() async throws {
        let server = try await TestServer.shared.value
        let vault = MemoryStorage()
        let session = try await server.person("Ann", vault: vault)
        var pass = try #require(JSONSerialization.jsonObject(with: vault.read()!) as? [String: Any])
        pass["record"] = ["id": session.account!.id, "name": "Ann", "wg": ""]
        vault.write(try JSONSerialization.data(withJSONObject: pass))

        let updated = server.phone(vault: vault)
        #expect(updated.account?.name == "Ann")
        #expect(updated.account?.hasPassword == false)
        await updated.renew()
        #expect(updated.account == session.account)
        #expect(updated.account?.hasPassword == true)
    }

    @Test func aNewNameReachesTheFlatmates() async throws {
        let server = try await TestServer.shared.value
        let (ann, ben) = (try await server.person("Ann"), try await server.person("Ben"))
        let annsHome = try await ann.create()
        let bensHome = try await ben.join(ann)
        let following = Task { await bensHome.follow() }
        let own = Task { await annsHome.follow() }
        defer {
            following.cancel()
            own.cancel()
        }

        try await ann.rename(to: "Anna")
        #expect(ann.account?.name == "Anna")
        try await until("the new name") { bensHome.flatmates.first?.name == "Anna" }
        try await until("the new name at home") { annsHome.people.first?.name == "Anna" }
        await #expect(throws: ServerError.self) { try await ann.rename(to: " ") }
        #expect(ann.account?.name == "Anna")
    }

    // The start of a JPEG is enough for the server to take it for one.
    private func jpeg(_ content: String) -> Data {
        Data([0xFF, 0xD8, 0xFF, 0xE0, 0, 0x10]) + Data("JFIF\0\r\n--\(content)".utf8)
    }

    @Test func aPictureOnAllOwnPhones() async throws {
        let server = try await TestServer.shared.value
        let (vault, picture) = (MemoryStorage(), MemoryStorage())
        let session = try await server.person("Ann", vault: vault, picture: picture)
        #expect(session.picture == nil)
        let other = server.phone()
        try await other.signIn(email: session.account!.email, password: password)
        let following = Task { await other.follow() }
        defer { following.cancel() }

        try await session.setPicture(jpeg("one"))
        #expect(session.picture == jpeg("one"))
        try await until("the picture") { other.picture == jpeg("one") }
        try await other.setPicture(jpeg("two"))
        #expect(other.picture == jpeg("two"))

        // Opening the app shows the one it knows, and then the current one.
        let again = server.phone(vault: vault, picture: picture)
        #expect(again.picture == jpeg("one"))
        let followingAgain = Task { await again.follow() }
        defer { followingAgain.cancel() }
        try await until("the second picture") { again.picture == jpeg("two") }

        try await again.setPicture(nil)
        #expect(again.picture == nil)
        try await until("no picture") { other.picture == nil }
        #expect(server.phone(vault: vault, picture: picture).picture == nil)

        await #expect(throws: ServerError.self) { try await again.setPicture(Data("no picture".utf8)) }
        #expect(again.picture == nil)
    }

    @Test func thePictureGoesWithTheUser() async throws {
        let server = try await TestServer.shared.value
        let picture = MemoryStorage()
        let session = try await server.person("Ann", picture: picture)
        try await session.setPicture(jpeg("one"))
        #expect(picture.read() != nil)
        session.signOut()
        #expect(session.picture == nil)
        #expect(picture.read() == nil)
    }

    @Test func aNewPassword() async throws {
        let server = try await TestServer.shared.value
        let vault = MemoryStorage()
        let session = try await server.person("Ann", vault: vault)
        let email = session.account!.email
        #expect(session.account?.hasPassword == true)
        let other = server.phone()
        try await other.signIn(email: email, password: password)
        let following = Task { await session.follow() }
        defer { following.cancel() }

        #expect(await problem { try await session.changePassword(from: "wrong", to: "another-one") } == .wrongPassword)
        #expect(await problem { try await session.changePassword(from: password, to: "short") } == .passwordShort)
        try await session.changePassword(from: password, to: "another-one")

        // Still signed in here, also after closing the app. Nowhere else.
        await session.renew()
        #expect(session.account?.name == "Ann")
        let again = server.phone(vault: vault)
        try await again.rename(to: "Anna")
        try await until("live changes to go on") { session.account?.name == "Anna" }
        // (The other phone learns of it with the next thing it asks for.)
        await #expect(throws: ServerError.self) { try await other.rename(to: "Ben") }
        try await until("the other phone to sign out") { other.account == nil }
        #expect(await problem { try await other.signIn(email: email, password: password) } == .wrongLogin)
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
        #expect(session.account?.hasPassword == false)
        #expect(provider.asked["old"] == "1")
        #expect(provider.asked["prompt"] == nil)
    }

    @Test func linkAProvider() async throws {
        let server = try await TestServer()
        let provider = try await TestProvider(for: server)
        provider.person = "Pat"
        let vault = MemoryStorage()
        let ann = try await server.person("Ann", vault: vault)
        let id = ann.account!.id
        let house = try await ann.providers()[0]
        #expect(try await ann.linkedProviders() == [])

        try await ann.signIn(with: house, visit: provider.visit)
        #expect(ann.account?.id == id)
        #expect(ann.account?.name == "Ann")
        #expect(ann.account?.hasPassword == true)
        #expect(try await ann.linkedProviders() == ["oidc"])
        #expect(server.phone(vault: vault).account?.id == id)
        let phone = server.phone()
        try await phone.signIn(with: house, visit: provider.visit)
        #expect(phone.account?.id == id)

        // It belongs to Ann now.
        let ben = try await server.person("Ben")
        #expect(
            await problem { try await ben.signIn(with: house, visit: provider.visit) } == .linkedElsewhere)
        #expect(ben.account?.name == "Ben")

        // Signing out half way through must not make a new account of it.
        await #expect(throws: SignInRefused.self) {
            try await ben.signIn(with: house) { page in
                ben.signOut()
                return try await provider.visit(page)
            }
        }
        #expect(ben.account == nil)

        try await ann.unlink(house)
        #expect(try await ann.linkedProviders() == [])
        try await phone.signIn(email: ann.account!.email, password: password)
        #expect(phone.account?.id == id)
    }
}
