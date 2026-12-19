import Foundation

/// PTP containers, little-endian: length, type, code, transaction id.
enum PtpCommand {
    static func getDeviceInfo(transactionId: UInt32) -> Data {
        var d = Data()
        func le<T: FixedWidthInteger>(_ value: T) { withUnsafeBytes(of: value.littleEndian) { d.append(contentsOf: $0) } }
        le(UInt32(12))
        le(UInt16(1))           // command
        le(UInt16(0x1001))      // GetDeviceInfo
        le(transactionId)
        return d
    }

    /// The code of a response or event container (bytes 6-7).
    static func responseCode(_ response: Data) -> UInt16? {
        guard response.count >= 8 else { return nil }
        let b = [UInt8](response.prefix(8))
        return UInt16(b[6]) | UInt16(b[7]) << 8
    }
}
