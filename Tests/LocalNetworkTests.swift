import XCTest
@testable import LivePhotoSpike

final class LocalNetworkTests: XCTestCase {
    func testLocalPeers() {
        for ip in ["10.0.0.2", "172.20.10.3", "192.168.1.9", "169.254.3.4", "127.0.0.1", "::1", "fe80::1", "fd00::5", "::ffff:192.168.1.9"] {
            XCTAssertTrue(LocalNetwork.isLocalPeer(ip), ip)
        }
    }

    func testOutsidePeers() {
        for ip in ["8.8.8.8", "172.32.0.1", "100.64.0.1", "2001:4860::1"] {
            XCTAssertFalse(LocalNetwork.isLocalPeer(ip), ip)
        }
    }
}
