import Foundation

/// Tells when something on the server has changed.
///
/// One connection for everybody who wants to know, open for as long as there is
/// somebody. The server only says that a record changed: whoever listens loads
/// what they need anew.
@MainActor
public final class Live {
    private unowned let server: Server
    private var listeners: [UUID: (topics: Set<String>, out: AsyncStream<Void>.Continuation)] = [:]

    /// What the server calls the current connection. Nil until it has said so.
    private var client: String?
    private var connection: Task<Void, any Error>?
    private var isRunning = false
    private var submission: Task<Void, Never>?

    init(server: Server) {
        self.server = server
    }

    /// Emits right away, whenever one of `topics` changes, and whenever a change
    /// may have gone unnoticed, like after a lost connection.
    ///
    /// A topic is `collection/id`, or `collection/*` for all records that the
    /// user may see.
    public func changes(of topics: String...) -> AsyncStream<Void> {
        // Several changes during one load only need one more.
        AsyncStream(bufferingPolicy: .bufferingNewest(1)) { out in
            let id = UUID()
            listeners[id] = (Set(topics), out)
            out.onTermination = { [weak self] _ in
                Task { @MainActor in self?.remove(id) }
            }
            out.yield()
            if client != nil { submit() }
            if !isRunning { Task { await run() } }
            isRunning = true
        }
    }

    /// For when the app comes back from the background, where iOS cuts
    /// connections without saying so.
    public func refresh() {
        report()
        connection?.cancel()
    }

    private func remove(_ id: UUID) {
        listeners[id] = nil
        if listeners.isEmpty {
            // A new one next time, too: the server allows no other account on it.
            client = nil
            connection?.cancel()
        } else if client != nil {
            submit()
        }
    }

    private func report(_ topic: String? = nil) {
        for listener in listeners.values where topic.map(listener.topics.contains) ?? true {
            listener.out.yield()
        }
    }

    private func run() async {
        var pause = 0.0
        while !listeners.isEmpty {
            let current = Task { try await listen() }
            connection = current
            let watchdog = Task {
                try await Task.sleep(for: .seconds(15))
                if client == nil { current.cancel() }
            }
            let result = await current.result
            watchdog.cancel()
            let wasConnected = client != nil
            client = nil
            if case .failure = result, !current.isCancelled {
                pause = wasConnected ? 0.5 : min(pause + 1, 5)
                try? await Task.sleep(for: .seconds(pause))
            }
        }
        isRunning = false
    }

    /// Follows one connection until it ends.
    private func listen() async throws {
        var request = server.request("api/realtime")
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        // The server ends it after five minutes without a change.
        request.timeoutInterval = 6 * 60
        let (bytes, response) = try await server.web.bytes(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }

        var event = ""
        for try await line in bytes.lines {
            if line.hasPrefix("event:") {
                event = String(line.dropFirst(6)).trimmingCharacters(in: .whitespaces)
            } else if line.hasPrefix("data:") {
                if event == "PB_CONNECT" {
                    struct Hello: Decodable { let clientId: String }
                    client = try JSONDecoder().decode(Hello.self, from: Data(line.dropFirst(5).utf8)).clientId
                    submit()
                } else {
                    report(event)
                }
            }
        }
        throw URLError(.networkConnectionLost)
    }

    /// Tells the server what to report. One after the other, as the last one it
    /// gets is the one that counts.
    private func submit() {
        let previous = submission
        submission = Task {
            await previous?.value
            guard let client, !listeners.isEmpty else { return }
            struct Wishes: Encodable { let clientId: String, subscriptions: [String] }
            let topics = Set(listeners.values.flatMap(\.topics)).sorted()
            do {
                try await server.send(
                    "POST", "api/realtime", body: Wishes(clientId: client, subscriptions: topics))
                // Something may have changed before the server knew.
                if client == self.client { report() }
            } catch {
                // Not right away, or a server that turns down everything would
                // be asked without a break.
                Task {
                    try? await Task.sleep(for: .seconds(3))
                    if client == self.client { connection?.cancel() }
                }
            }
        }
    }
}
