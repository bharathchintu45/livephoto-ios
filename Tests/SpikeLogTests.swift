import XCTest
@testable import LivePhotoSpike

final class SpikeLogTests: XCTestCase {
    func testRedactKeepsOnlySchemeAndHostOfURLs() {
        XCTAssertEqual(SpikeLog.redact("PUT https://s3.livephoto.in/bucket/a.jpg?X-Amz-Signature=abc done"),
                       "PUT https://s3.livephoto.in/… done")
    }

    func testRedactHidesBearerTokensAndJWTs() {
        XCTAssertEqual(SpikeLog.redact("Authorization: Bearer abc.def"), "Authorization: Bearer [redacted]")
        XCTAssertEqual(SpikeLog.redact("token eyJhbGciOi.eyJzdWIi.sig-_1"), "token [jwt]")
    }

    func testAddWritesATimestampedLineToTheFile() throws {
        let log = SpikeLog(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        log.add("ftp", "hello")
        let text = try String(contentsOf: log.fileURL, encoding: .utf8)
        XCTAssertNotNil(text.range(of: #"^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}Z \[ftp\] hello\n$"#,
                                   options: .regularExpression), text)
    }
}
