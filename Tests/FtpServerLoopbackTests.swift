import CryptoKit
import UIKit
import XCTest
@testable import LivePhotoSpike

final class FtpServerLoopbackTests: XCTestCase {
    private var inbox: URL!

    /// Each test has its own control port: a stopped NWListener frees its port asynchronously.
    @MainActor
    private func startServer(port: UInt16, maxFileBytes: Int64 = 200 * 1024 * 1024) async throws -> FtpServer {
        inbox = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let server = FtpServer(inbox: inbox)
        var config = FtpConfig(password: "12345678", port: port, passivePorts: 41000...41010)
        config.maxFileBytes = maxFileBytes
        try server.start(config)
        addTeardownBlock { server.stop() }
        try await eventually { server.state == .listening(port: port) }
        return server
    }

    @MainActor
    private func eventually(_ seconds: Double = 5, _ condition: () -> Bool) async throws {
        let end = Date().addingTimeInterval(seconds)
        while !condition() {
            if Date() > end { return XCTFail("condition not met in \(seconds) s") }
            try await Task.sleep(nanoseconds: 20_000_000)
        }
    }

    private func jpeg() -> Data {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 100, height: 100)).image { ctx in
            for x in 0..<10 {
                for y in 0..<10 {
                    UIColor(hue: CGFloat(x * 10 + y) / 100, saturation: 0.8, brightness: 0.9, alpha: 1).setFill()
                    ctx.fill(CGRect(x: x * 10, y: y * 10, width: 10, height: 10))
                }
            }
        }
        return image.jpegData(compressionQuality: 0.9)!
    }

    private func files(_ folder: String) -> [String] {
        (try? FileManager.default.contentsOfDirectory(atPath: inbox.appendingPathComponent(folder).path)) ?? []
    }

    private func upload(_ c: TestFtpClient, name: String, bytes: Data, storFirst: Bool = false) async throws -> Int {
        let port = try await c.pasv()
        if storFirst {
            try await c.send("STOR \(name)")
            let opening = try await c.readReply()
            XCTAssertEqual(opening.code, 150)
            try await c.openData(port: port)
        } else {
            try await c.openData(port: port)
            try await c.send("STOR \(name)")
            let opening = try await c.readReply()
            XCTAssertEqual(opening.code, 150)
        }
        try? await c.sendData(bytes)
        try? await c.closeData()
        return try await c.readReply().code
    }

    @MainActor
    func testUploadsJpegOverPasv() async throws {
        let server = try await startServer(port: 2621)
        let c = TestFtpClient()
        defer { c.close() }
        try await c.connect(port: 2621)
        try await c.login()
        let data = jpeg()
        let code = try await upload(c, name: "DSC00001.JPG", bytes: data)
        XCTAssertEqual(code, 226)
        try await eventually { server.received.count == 1 }
        let photo = try XCTUnwrap(server.received.first)
        XCTAssertEqual(photo.bytes, Int64(data.count))
        XCTAssertEqual(photo.sha256, SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined())
        XCTAssertEqual(photo.originalName, "DSC00001.JPG")
        XCTAssertEqual(files("complete"), [photo.storedName])
        XCTAssertEqual(try Data(contentsOf: photo.fileURL), data)
    }

    @MainActor
    func testStorBeforeDataConnect() async throws {
        let server = try await startServer(port: 2622)
        let c = TestFtpClient()
        defer { c.close() }
        try await c.connect(port: 2622)
        try await c.login()
        let code = try await upload(c, name: "a.jpg", bytes: jpeg(), storFirst: true)
        XCTAssertEqual(code, 226)
        try await eventually { server.received.count == 1 }
    }

    @MainActor
    func testDataConnectBeforeStor() async throws {
        let server = try await startServer(port: 2623)
        let c = TestFtpClient()
        defer { c.close() }
        try await c.connect(port: 2623)
        try await c.login()
        let code = try await upload(c, name: "a.jpg", bytes: jpeg(), storFirst: false)
        XCTAssertEqual(code, 226)
        try await eventually { server.received.count == 1 }
    }

    @MainActor
    func testCutTransferIsIncomplete() async throws {
        let server = try await startServer(port: 2624)
        let c = TestFtpClient()
        defer { c.close() }
        try await c.connect(port: 2624)
        try await c.login()
        let data = jpeg()
        let code = try await upload(c, name: "a.jpg", bytes: data.prefix(data.count / 2))
        XCTAssertEqual(code, 551)
        XCTAssertTrue(server.received.isEmpty)
        XCTAssertEqual(files("receiving").count, 1)
        XCTAssertTrue(files("complete").isEmpty)
    }

    @MainActor
    func testSixtySequentialUploads() async throws {
        let server = try await startServer(port: 2625)
        let c = TestFtpClient()
        defer { c.close() }
        try await c.connect(port: 2625)
        try await c.login()
        let data = jpeg()
        for i in 1...60 {
            let code = try await upload(c, name: "DSC\(i).JPG", bytes: data)
            XCTAssertEqual(code, 226, "photo \(i)")
        }
        try await eventually { server.received.count == 60 }
    }

    @MainActor
    func testRawIsAcceptedAndDropped() async throws {
        let server = try await startServer(port: 2626)
        let c = TestFtpClient()
        defer { c.close() }
        try await c.connect(port: 2626)
        try await c.login()
        let raw = Data((0..<10_240).map { _ in UInt8.random(in: 0...255) })
        let code = try await upload(c, name: "DSC00001.ARW", bytes: raw)
        XCTAssertEqual(code, 226)
        XCTAssertTrue(server.received.isEmpty)
        XCTAssertTrue(files("receiving").isEmpty)
        XCTAssertTrue(files("complete").isEmpty)
    }

    @MainActor
    func testRetrIsRefused() async throws {
        _ = try await startServer(port: 2627)
        let c = TestFtpClient()
        defer { c.close() }
        try await c.connect(port: 2627)
        try await c.login()
        try await c.send("RETR a.jpg")
        let reply = try await c.readReply()
        XCTAssertEqual(reply.code, 550)
    }

    @MainActor
    func testTooLargeIsRefused() async throws {
        let server = try await startServer(port: 2628, maxFileBytes: 50_000)
        let c = TestFtpClient()
        defer { c.close() }
        try await c.connect(port: 2628)
        try await c.login()
        let big = Data((0..<60_000).map { _ in UInt8.random(in: 0...255) })
        let code = try await upload(c, name: "big.jpg", bytes: big)
        XCTAssertEqual(code, 552)
        XCTAssertTrue(server.received.isEmpty)
        XCTAssertTrue(files("receiving").isEmpty)
        XCTAssertTrue(files("complete").isEmpty)
    }
}
