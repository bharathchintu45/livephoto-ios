import XCTest
@testable import LivePhotoSpike

/// Records every request and answers with canned JSON.
final class StubProtocol: URLProtocol {
    static var requests: [URLRequest] = []
    static var bodies: [Data] = []
    private static var status = 200
    private static var response = Data()

    static func reset() {
        requests = []
        bodies = []
    }

    static func respond(_ code: Int, _ json: String) {
        status = code
        response = Data(json.utf8)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        Self.requests.append(request)
        Self.bodies.append(request.httpBody ?? request.httpBodyStream.map(Self.read) ?? Data())
        let r = HTTPURLResponse(url: request.url!, statusCode: Self.status, httpVersion: "HTTP/1.1",
                                headerFields: ["Content-Type": "application/json"])!
        client?.urlProtocol(self, didReceive: r, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Self.response)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}

    private static func read(_ stream: InputStream) -> Data {
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while true {
            let n = stream.read(&buffer, maxLength: buffer.count)
            if n <= 0 { return data }
            data.append(buffer, count: n)
        }
    }
}

final class UploadApiTests: XCTestCase {
    private var urlSession: URLSession!

    override func setUp() {
        super.setUp()
        StubProtocol.reset()
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubProtocol.self]
        urlSession = URLSession(configuration: config)
    }

    private var api: ApiClient {
        ApiClient(session: AuthSession(accessToken: "AT", refreshToken: "RT"), urlSession: urlSession)
    }

    private func sentBody() throws -> NSDictionary {
        let object = try JSONSerialization.jsonObject(with: StubProtocol.bodies[0])
        return NSDictionary(dictionary: try XCTUnwrap(object as? [String: Any]))
    }

    private func assertSent(_ method: String, _ url: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(StubProtocol.requests.count, 1, file: file, line: line)
        XCTAssertEqual(StubProtocol.requests.first?.httpMethod, method, file: file, line: line)
        XCTAssertEqual(StubProtocol.requests.first?.url?.absoluteString, url, file: file, line: line)
    }

    func testSignInRequest() async throws {
        StubProtocol.respond(200, #"{"access_token":"AT","refresh_token":"RT"}"#)
        let session = try await AuthClient(urlSession: urlSession).signIn(email: "a@b.test", password: "pw")
        XCTAssertEqual(session.accessToken, "AT")
        XCTAssertEqual(session.refreshToken, "RT")
        assertSent("POST", "https://hvnjewnrrbkdvjlmemzq.supabase.co/auth/v1/token?grant_type=password")
        XCTAssertEqual(StubProtocol.requests[0].value(forHTTPHeaderField: "apikey"), Config.supabaseAnonKey)
        XCTAssertEqual(try sentBody(), ["email": "a@b.test", "password": "pw"] as NSDictionary)
    }

    func testEventsRequest() async throws {
        StubProtocol.respond(200, #"{"items":[{"id":"e1","name":"Test","status":"live","studioId":"s1","slug":"t","eventDate":null}]}"#)
        let events = try await api.events()
        XCTAssertEqual(events.map(\.id), ["e1"])
        XCTAssertEqual(events.first?.name, "Test")
        XCTAssertEqual(events.first?.status, "live")
        assertSent("GET", "https://api.livephoto.in/api/events")
        XCTAssertEqual(StubProtocol.requests[0].value(forHTTPHeaderField: "Authorization"), "Bearer AT")
    }

    func testCreateUploadSession() async throws {
        StubProtocol.respond(201, #"{"uploadSessionId":"u1"}"#)
        let id = try await api.createUploadSession(eventId: "e1")
        XCTAssertEqual(id, "u1")
        assertSent("POST", "https://api.livephoto.in/api/events/e1/upload-sessions")
        XCTAssertEqual(try sentBody(), ["source": "web", "clientLabel": "iPhone Phase 0 test"] as NSDictionary)
    }

    func testPresignBatchShape() async throws {
        StubProtocol.respond(200, """
        {"results":[
          {"clientId":"c1","status":"upload","photoId":"p1","url":"https://s.example/p1?sig=1","method":"PUT",
           "headers":{"Content-Type":"image/jpeg"},"expiresAt":"2026-12-19T00:00:00Z"},
          {"clientId":"c2","status":"duplicate","photoId":"p2"},
          {"clientId":"c3","status":"rejected","code":"TOO_LARGE","reason":"Too big"}
        ]}
        """)
        let file = PresignFile(clientId: "c1", filename: "t1.jpg", sizeBytes: 10, mimeType: "image/jpeg",
                               checksumSha256: String(repeating: "a", count: 64))
        let results = try await api.presign(eventId: "e1", uploadSessionId: "u1", files: [file])
        XCTAssertEqual(results.count, 3)
        guard case let .upload(clientId, photoId, url, headers) = results[0] else { return XCTFail("\(results[0])") }
        XCTAssertEqual(clientId, "c1")
        XCTAssertEqual(photoId, "p1")
        XCTAssertEqual(url.absoluteString, "https://s.example/p1?sig=1")
        XCTAssertEqual(headers, ["Content-Type": "image/jpeg"])
        guard case .duplicate("c2", "p2") = results[1] else { return XCTFail("\(results[1])") }
        guard case .rejected("c3", "TOO_LARGE", "Too big") = results[2] else { return XCTFail("\(results[2])") }
        assertSent("POST", "https://api.livephoto.in/api/events/e1/photos/presign")
        let expected: NSDictionary = [
            "uploadSessionId": "u1",
            "files": [["clientId": "c1", "filename": "t1.jpg", "sizeBytes": 10, "mimeType": "image/jpeg",
                       "checksumSha256": String(repeating: "a", count: 64)] as [String: Any]],
        ]
        XCTAssertEqual(try sentBody(), expected)
    }

    func testCompleteRequest() async throws {
        StubProtocol.respond(200, #"{"results":[{"photoId":"p1","status":"queued"}]}"#)
        let results = try await api.complete(eventId: "e1", photoIds: ["p1"])
        XCTAssertEqual(results.map(\.photoId), ["p1"])
        XCTAssertEqual(results.map(\.status), ["queued"])
        assertSent("POST", "https://api.livephoto.in/api/events/e1/photos/complete")
        XCTAssertEqual(try sentBody(), ["photoIds": ["p1"]] as NSDictionary)
    }

    func testErrorsCarryNoURL() async throws {
        StubProtocol.respond(403, #"{"title":"Forbidden"}"#)
        do {
            _ = try await api.events()
            XCTFail("expected an error")
        } catch let error as ApiError {
            XCTAssertEqual(error.status, 403)
            XCTAssertEqual(error.title, "Forbidden")
            XCTAssertFalse(String(describing: error).contains("https://"))
        }
    }

    func testTestImageIsJpeg() {
        let data = TestImage.make(index: 1)
        XCTAssertEqual(Array(data.prefix(3)), [0xFF, 0xD8, 0xFF])
        XCTAssertGreaterThan(data.count, 8_000_000)   // big enough to still be uploading after the lock
    }
}
