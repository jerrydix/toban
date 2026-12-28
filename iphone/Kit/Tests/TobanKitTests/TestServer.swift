import Foundation
import Network
import Testing

@testable import TobanKit

let password = "only-for-tests"

func unique(_ prefix: String) -> String { "\(prefix) \(UUID().uuidString.prefix(8))" }

/// Waits until `check` holds, for things that arrive on their own.
@MainActor
func until(_ what: Comment, _ check: () -> Bool) async throws {
    for _ in 0..<1000 where !check() { try await Task.sleep(for: .milliseconds(10)) }
    try #require(check(), what)
}

/// A real PocketBase with this project's rules and functions. Run
/// pocketbase/build.sh once to get it.
@MainActor
final class TestServer {
    private(set) var url = URL(string: "http://127.0.0.1")!
    private var process: Process?
    private var input: Pipe?
    private let folder = FileManager.default.temporaryDirectory.appending(path: "toban-\(UUID().uuidString)")
    private static let project = URL(filePath: #filePath).appending(path: "../../../../../pocketbase").standardized

    /// One for all tests that do not switch it off.
    static let shared = Task { try await TestServer() }

    init() async throws {
        try run(["superuser", "upsert", "admin@example.com", password]).waitUntilExit()
        try await start(port: .random(in: 20_000..<60_000))
        // Passkeys belong to the address in the server's settings. That needs a
        // name, so `TestDevice` takes the one address for the other.
        try await admin().send(
            "PATCH", "api/settings", body: ["meta": ["appURL": "http://localhost:\(url.port!)"]])
    }

    private func run(_ arguments: [String]) throws -> Process {
        let process = Process()
        let input = Pipe()
        process.executableURL = URL(filePath: "/bin/sh")
        // PocketBase would go on without the tests. This ends it as soon as
        // nobody holds the other end of the pipe any more.
        let script = arguments[0] == "serve" ? #""$0" "$@" & cat >/dev/null; kill $!; wait"# : #"exec "$0" "$@""#
        process.arguments =
            ["-c", script, Self.project.appending(path: "bin/pocketbase").path] + arguments + [
                "--dir=\(folder.path)",
                "--hooksDir=\(Self.project.appending(path: "pb_hooks").path)",
                "--migrationsDir=\(Self.project.appending(path: "pb_migrations").path)",
            ]
        process.standardInput = input
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        self.input = input
        return process
    }

    private func start(port: Int) async throws {
        url = URL(string: "http://127.0.0.1:\(port)")!
        process = try run(["serve", "--http=127.0.0.1:\(port)", "--automigrate=false", "--hooksWatch=false"])
        for _ in 0..<200 {
            if (try? await Server(url: url).send("GET", "api/health")) != nil { return }
            try await Task.sleep(for: .milliseconds(50))
        }
        Issue.record("PocketBase did not start. Is pocketbase/build.sh done?")
    }

    /// Runs `body` while the server cannot be reached.
    func outage(_ body: () async throws -> Void) async throws {
        try input?.fileHandleForWriting.close()
        process?.waitUntilExit()
        try await body()
        try await start(port: url.port!)
    }

    /// Somebody who may do everything.
    func admin() async throws -> Server {
        struct Pass: Decodable { let token: String }
        let server = Server(url: url)
        let data = try await server.send(
            "POST", "api/collections/_superusers/auth-with-password",
            body: ["identity": "admin@example.com", "password": password])
        server.token = try JSONDecoder().decode(Pass.self, from: data).token
        return server
    }

    /// The app on a phone that has never been used.
    func phone(
        vault: any Storage = MemoryStorage(), copy: any Storage = MemoryStorage(),
        picture: any Storage = MemoryStorage()
    ) -> Session {
        Session(server: Server(url: url), vault: vault, copy: copy, picture: picture)
    }

    /// The app on somebody's own phone, signed in to a new account.
    func person(
        _ name: String, vault: any Storage = MemoryStorage(), picture: any Storage = MemoryStorage()
    ) async throws -> Session {
        let session = phone(vault: vault, picture: picture)
        try await session.signUp(
            name: name, email: "\(UUID().uuidString.lowercased())@example.com", password: password)
        return session
    }
}

extension Session {
    /// Moves into a new apartment.
    func create(_ roles: [Role] = [], name: String = unique("Flat")) async throws -> Household {
        try await Apartments(session: self).create(name: name, roles: roles)
        return try await home()
    }

    func join(_ other: Session) async throws -> Household {
        let all = Apartments(session: self)
        await all.reload()
        try await all.join(try #require(all.all?.first { $0.id == other.account?.wgID }))
        return try await home()
    }

    func home() async throws -> Household {
        let household = Household(session: self, wgID: try #require(account?.wgID))
        await household.load()
        return household
    }
}

/// A sign-in provider like Google, as far as the app has to do with it.
@MainActor
final class TestProvider {
    private let listener: NWListener
    /// Who signs in next. Nil presses "cancel".
    var person: String?
    private(set) var asked: [String: String] = [:]

    init(for server: TestServer, name: String = "oidc") async throws {
        listener = try NWListener(using: .tcp, on: .any)
        listener.newConnectionHandler = { connection in
            connection.start(queue: .main)
            connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { data, _, _, _ in
                MainActor.assumeIsolated {
                    let answer = self.answer(String(decoding: data ?? Data(), as: UTF8.self))
                    connection.send(content: Data(answer.utf8), completion: .contentProcessed { _ in connection.cancel() })
                }
            }
        }
        listener.start(queue: .main)
        try await until("the provider") { listener.port?.rawValue ?? 0 != 0 }

        struct Settings: Encodable {
            struct OAuth2: Encodable { let enabled = true, providers: [[String: String]] }
            let oauth2: OAuth2
        }
        let url = "http://127.0.0.1:\(listener.port!.rawValue)"
        try await server.admin().send("PATCH", "api/collections/users", body: Settings(oauth2: .init(providers: [[
            "name": name, "displayName": "House login", "clientId": "toban", "clientSecret": password,
            "authURL": "\(url)/authorize?old=1", "tokenURL": "\(url)/token", "userInfoURL": "\(url)/userinfo",
        ]])))
    }

    private func answer(_ request: String) -> String {
        var body = "{}"
        if request.contains(" /token") {
            let text = request.components(separatedBy: "\r\n\r\n").last!
            var form = URLComponents()
            form.percentEncodedQuery = text
            let right = form.queryItems?.first { $0.name == "code" }?.value == "a+b/c="
                && form.queryItems?.first { $0.name == "redirect_uri" }?.value == asked["redirect_uri"]
            body = right ? #"{"access_token":"x","token_type":"Bearer","expires_in":60}"# : #"{"error":"invalid_grant"}"#
        } else if let person {
            body = #"{"sub":"1","name":"\#(person)","email":"\#(person)@example.com","email_verified":true}"#
        }
        return "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: \(body.utf8.count)\r\nConnection: close\r\n\r\n\(body)"
    }

    /// Does what the browser and the user do on the provider's page, and returns
    /// the address the browser is sent to in the end.
    func visit(_ page: URL) async throws -> URL {
        let items = URLComponents(url: page, resolvingAgainstBaseURL: false)?.queryItems ?? []
        asked = Dictionary(items.map { ($0.name, $0.value ?? "") }) { $1 }
        var back = URLComponents(string: try #require(asked["redirect_uri"]))!
        back.percentEncodedQuery =
            "state=\(asked["state"] ?? "")&" + (person == nil ? "error=access_denied" : "code=a%2Bb%2Fc%3D")
        let (_, response) = try await URLSession.shared.data(from: back.url!, delegate: StopAtRedirect())
        let place = try #require((response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Location"))
        return URL(string: place)!
    }
}

private final class StopAtRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest
    ) async -> URLRequest? { nil }
}
