import XCTest
@testable import LivePhotoSpike

final class PtpCommandTests: XCTestCase {
    func testGetDeviceInfoContainer() {
        XCTAssertEqual([UInt8](PtpCommand.getDeviceInfo(transactionId: 1)),
                       [0x0C, 0x00, 0x00, 0x00, 0x01, 0x00, 0x01, 0x10, 0x01, 0x00, 0x00, 0x00])
    }

    func testResponseCodeParsing() {
        let ok = Data([0x0C, 0, 0, 0, 0x03, 0x00, 0x01, 0x20, 0x01, 0, 0, 0])
        XCTAssertEqual(PtpCommand.responseCode(ok), 0x2001)
        XCTAssertNil(PtpCommand.responseCode(Data([0x01, 0x02])))
    }
}
