import XCTest
@testable import LivePhotoSpike

final class KeepAliveTests: XCTestCase {
    func testSilentWavHeader() {
        let d = SilentWav.make(seconds: 1, sampleRate: 44_100)
        XCTAssertEqual(d.count, 44 + 88_200)
        func text(_ r: Range<Int>) -> String { String(decoding: d[r], as: UTF8.self) }
        func le(_ r: Range<Int>) -> Int { d[r].reversed().reduce(0) { $0 << 8 | Int($1) } }
        XCTAssertEqual(text(0..<4), "RIFF")
        XCTAssertEqual(text(8..<12), "WAVE")
        XCTAssertEqual(text(12..<16), "fmt ")
        XCTAssertEqual(le(20..<22), 1)      // PCM
        XCTAssertEqual(le(22..<24), 1)      // mono
        XCTAssertEqual(le(34..<36), 16)     // bits
        XCTAssertEqual(text(36..<40), "data")
        XCTAssertEqual(le(40..<44), 88_200)
        XCTAssertTrue(d[44...].allSatisfy { $0 == 0 })
    }

    func testTrackerLongestGap() {
        var tracker = HeartbeatTracker()
        for t in [0.0, 30, 60, 250, 280] { tracker.record(Date(timeIntervalSince1970: t)) }
        XCTAssertEqual(tracker.longestGap, 190)
        XCTAssertEqual(tracker.count, 5)
    }
}
