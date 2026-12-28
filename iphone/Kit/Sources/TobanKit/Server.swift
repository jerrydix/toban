import Foundation

/// The connection to PocketBase.
@MainActor
public final class Server {
    public let url: URL
    public private(set) lazy var live = Live(server: self)

    /// Of whoever is signed in, see `Session`.
    var token: String?

    /// Called when the server turns `token` down.
    var tokenRefused: () -> Void = {}

    let web: URLSession = {
        let settings = URLSessionConfiguration.ephemeral
        // Gives up on a server that does not answer. A tick made on a network
        // that swallows everything would never be reported as unsaved.
        settings.timeoutIntervalForRequest = 15
        settings.requestCachePolicy = .reloadIgnoringLocalCacheData
        settings.httpShouldSetCookies = false
        return URLSession(configuration: settings)
    }()

    public init(url: URL) {
        self.url = url
    }

    func request(_ path: String, query: [URLQueryItem] = [], isAnonymous: Bool = false) -> URLRequest {
        var address = URLComponents(url: url.appending(path: path), resolvingAgainstBaseURL: false)!
        if !query.isEmpty { address.queryItems = query }
        var request = URLRequest(url: address.url!)
        if let token, !isAnonymous { request.setValue(token, forHTTPHeaderField: "Authorization") }
        return request
    }

    /// Throws a `ServerError` for every answer that is not a success.
    @discardableResult
    func send(
        _ method: String, _ path: String, query: [URLQueryItem] = [], body: (any Encodable)? = nil,
        isAnonymous: Bool = false
    ) async throws -> Data {
        var request = request(path, query: query, isAnonymous: isAnonymous)
        request.httpMethod = method
        if let body {
            request.httpBody = try JSONEncoder().encode(body)
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        return try await answer(to: request, path)
    }

    private func answer(to request: URLRequest, _ path: String) async throws -> Data {
        let (data, response) = try await web.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        // (`Session.renew` deals with its own answer.)
        if status == 401, let token, !path.hasSuffix("/auth-refresh"),
            request.value(forHTTPHeaderField: "Authorization") == token
        {
            tokenRefused()
        }
        guard 200..<300 ~= status else { throw ServerError(status: status, path: path, data: data) }
        return data
    }

    func get<T: Decodable>(_ path: String, query: [URLQueryItem] = []) async throws -> T {
        try JSONDecoder().decode(T.self, from: await send("GET", path, query: query))
    }

    /// All records of a collection that fit, or as many as there can be in one
    /// answer, which is far more than this app ever has.
    func records<T: Decodable>(
        _ collection: String, filter: String? = nil, sort: String? = nil, expand: String? = nil
    ) async throws -> [T] {
        let query = [
            "perPage": "1000", "skipTotal": "1", "filter": filter, "sort": sort, "expand": expand,
        ]
        let page: Page<T> = try await get(
            "api/collections/\(collection)/records",
            query: query.compactMap { name, value in value.map { URLQueryItem(name: name, value: $0) } })
        return page.items
    }

    private struct Page<Record: Decodable>: Decodable {
        let items: [Record]
    }

    /// Returns the record as it is now.
    @discardableResult
    func update(_ collection: String, _ id: String, _ changes: any Encodable) async throws -> Data {
        try await send("PATCH", "api/collections/\(collection)/records/\(id)", body: changes)
    }

    /// Puts a JPEG into `field` of a record, and returns the record.
    func upload(_ jpeg: Data, as field: String, to collection: String, _ id: String) async throws -> Data {
        let path = "api/collections/\(collection)/records/\(id)"
        let border = UUID().uuidString
        var request = request(path)
        request.httpMethod = "PATCH"
        request.setValue("multipart/form-data; boundary=\(border)", forHTTPHeaderField: "Content-Type")
        request.httpBody =
            Data(
                """
                --\(border)\r
                Content-Disposition: form-data; name="\(field)"; filename="\(field).jpg"\r
                Content-Type: image/jpeg\r
                \r

                """.utf8) + jpeg + Data("\r\n--\(border)--\r\n".utf8)
        return try await answer(to: request, path)
    }
}

/// The server said no.
public struct ServerError: Error {
    public let status: Int
    let path: String

    /// The reason given by the functions in pocketbase/pb_hooks.
    let result: String?

    /// What is wrong with which field, if the server says so.
    let fields: [String: String]

    /// Set if this was only the first half of signing in, see `CodeNeeded`.
    let mfaID: String?

    /// Whether this came from PocketBase, not from something in front of it.
    let isGenuine: Bool

    init(status: Int, path: String, data: Data) {
        struct Problem: Decodable { let code: String? }
        struct Body: Decodable {
            let status: Int?, result: String?, data: [String: Problem]?, mfaId: String?
            enum CodingKeys: CodingKey { case status, result, data, mfaId }
            init(from decoder: any Decoder) throws {
                let body = try decoder.container(keyedBy: CodingKeys.self)
                status = try? body.decode(Int.self, forKey: .status)
                result = try? body.decode(String.self, forKey: .result)
                data = try? body.decode([String: Problem].self, forKey: .data)
                mfaId = try? body.decode(String.self, forKey: .mfaId)
            }
        }
        let body = try? JSONDecoder().decode(Body.self, from: data)
        self.status = status
        self.path = path
        result = body?.result
        fields = (body?.data ?? [:]).mapValues { $0.code ?? "" }
        mfaID = body?.mfaId
        isGenuine = body?.status != nil || body?.result != nil || mfaID != nil
    }
}

/// Whether the server was not reached: there is no network, or something in
/// between answered instead of PocketBase.
public func isUnreachable(_ error: any Error) -> Bool {
    if let error = error as? ServerError { return !error.isGenuine }
    return error is URLError
}
