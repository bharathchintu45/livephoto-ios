import XCTest
@testable import LivePhotoSpike

final class JpegCheckTests: XCTestCase {
    private let head = Data([0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10])

    func testCompleteJpeg() {
        XCTAssertEqual(JpegCheck.classify(head: head, tail: Data([0x01, 0x02, 0xFF, 0xD9]), size: 5000, originalName: "a.jpg"), .jpeg)
    }

    func testMissingEndMarkerIsIncomplete() {
        XCTAssertEqual(JpegCheck.classify(head: head, tail: Data([0x01, 0x02, 0x03]), size: 5000, originalName: "a.jpg"), .incomplete)
    }

    func testNonJpegContent() {
        XCTAssertEqual(JpegCheck.classify(head: Data([0x00, 0x01, 0x02]), tail: Data([0xFF, 0xD9]), size: 5000, originalName: "a.jpg"), .notJpeg)
    }

    func testSkippedExtensionsWinOverContent() {
        XCTAssertEqual(JpegCheck.classify(head: head, tail: Data([0xFF, 0xD9]), size: 5000, originalName: "DSC00001.ARW"), .skipped("arw"))
        XCTAssertEqual(JpegCheck.classify(head: Data([0, 0]), tail: Data(), size: 5000, originalName: "DCIM/IMG_0001.HEIC"), .skipped("heic"))
    }

    func testTinyJpegIsIncomplete() {
        XCTAssertEqual(JpegCheck.classify(head: head, tail: Data([0xFF, 0xD9]), size: 500, originalName: "a.jpg"), .incomplete)
    }
}
