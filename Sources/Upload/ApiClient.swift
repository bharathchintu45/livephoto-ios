import Foundation

/// A failed HTTP call. Holds no URL, so it is safe to log.
struct ApiError: Error {
    let status: Int
    let title: String
}

/// problem+json from our API; `msg` and `error_description` are Supabase's names.
private struct Problem: Decodable {
    let title: String?
    let msg: String?
    let error_description: String?
}

enum Http {
    static func send<T: Decodable>(_ request: URLRequest, with urlSession: URLSession) async throws -> T {
        let (data, response) = try await urlSession.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            let problem = try? JSONDecoder().decode(Problem.self, from: data)
            throw ApiError(status: status, title: problem?.title ?? problem?.msg ?? problem?.error_description ?? "HTTP \(status)")
        }
        return try JSONDecoder().decode(T.self, from: data)
    }
}

struct EventSummary: Decodable, Identifiable {
    let id: String
    let name: String
    let status: String
}

struct PresignFile: Encodable {
    let clientId: String
    let filename: String
    let sizeBytes: Int64
    let mimeType: String
    let checksumSha256: String
}

enum PresignResult: Decodable {
    case upload(clientId: String, photoId: String, url: URL, headers: [String: String])
    case duplicate(clientId: String, photoId: String)
    case rejected(clientId: String, code: String, reason: String)

    private enum Keys: String, CodingKey { case status, clientId, photoId, url, headers, code, reason }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        let clientId = try c.decode(String.self, forKey: .clientId)
        switch try c.decode(String.self, forKey: .status) {
        case "upload":
            self = .upload(clientId: clientId,
                           photoId: try c.decode(String.self, forKey: .photoId),
                           url: try c.decode(URL.self, forKey: .url),
                           headers: try c.decode([String: String].self, forKey: .headers))
        case "duplicate":
            self = .duplicate(clientId: clientId, photoId: try c.decode(String.self, forKey: .photoId))
        case "rejected":
            self = .rejected(clientId: clientId,
                             code: try c.decode(String.self, forKey: .code),
                             reason: try c.decode(String.self, forKey: .reason))
        case let other:
            throw DecodingError.dataCorruptedError(forKey: .status, in: c, debugDescription: "unknown status \(other)")
        }
    }
}

struct ApiClient {
    let session: AuthSession
    var urlSession: URLSession = .shared

    private struct Items: Decodable { let items: [EventSummary] }
    private struct SessionCreated: Decodable { let uploadSessionId: String }
    private struct SessionBody: Encodable { let source: String; let clientLabel: String }
    private struct PresignBody: Encodable { let uploadSessionId: String; let files: [PresignFile] }
    private struct Presigned: Decodable { let results: [PresignResult] }
    private struct CompleteBody: Encodable { let photoIds: [String] }
    private struct Completed: Decodable {
        struct Row: Decodable { let photoId: String; let status: String }
        let results: [Row]
    }

    func events() async throws -> [EventSummary] {
        let r: Items = try await call("GET", "api/events")
        return r.items
    }

    func createUploadSession(eventId: String) async throws -> String {
        let r: SessionCreated = try await call("POST", "api/events/\(eventId)/upload-sessions",
                                               body: SessionBody(source: "web", clientLabel: "iPhone Phase 0 test"))
        return r.uploadSessionId
    }

    func presign(eventId: String, uploadSessionId: String, files: [PresignFile]) async throws -> [PresignResult] {
        let r: Presigned = try await call("POST", "api/events/\(eventId)/photos/presign",
                                          body: PresignBody(uploadSessionId: uploadSessionId, files: files))
        return r.results
    }

    func complete(eventId: String, photoIds: [String]) async throws -> [(photoId: String, status: String)] {
        let r: Completed = try await call("POST", "api/events/\(eventId)/photos/complete", body: CompleteBody(photoIds: photoIds))
        return r.results.map { ($0.photoId, $0.status) }
    }

    private func call<T: Decodable>(_ method: String, _ path: String, body: (any Encodable)? = nil) async throws -> T {
        var request = URLRequest(url: Config.apiBaseURL.appendingPathComponent(path))
        request.httpMethod = method
        request.setValue("Bearer \(session.accessToken)", forHTTPHeaderField: "Authorization")
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONEncoder().encode(body)
        }
        return try await Http.send(request, with: urlSession)
    }
}
