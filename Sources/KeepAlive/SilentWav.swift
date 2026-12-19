import Foundation

enum SilentWav {
    /// A mono 16-bit PCM WAV file of silence.
    static func make(seconds: Double, sampleRate: Int) -> Data {
        let dataSize = Int(seconds * Double(sampleRate)) * 2
        var d = Data()
        func le<T: FixedWidthInteger>(_ value: T) { withUnsafeBytes(of: value.littleEndian) { d.append(contentsOf: $0) } }
        d.append(contentsOf: "RIFF".utf8)
        le(UInt32(36 + dataSize))
        d.append(contentsOf: "WAVEfmt ".utf8)
        le(UInt32(16))                  // fmt chunk size
        le(UInt16(1))                   // PCM
        le(UInt16(1))                   // mono
        le(UInt32(sampleRate))
        le(UInt32(sampleRate * 2))      // bytes per second
        le(UInt16(2))                   // block align
        le(UInt16(16))                  // bits per sample
        d.append(contentsOf: "data".utf8)
        le(UInt32(dataSize))
        d.append(Data(count: dataSize))
        return d
    }
}
