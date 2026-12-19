import Foundation

struct FtpCommand: Equatable {
    let verb: String
    let argument: String

    /// One control line: CR/LF stripped, verb upper-cased, argument = everything after the first space.
    static func parse(_ line: String) -> FtpCommand? {
        let trimmed = line.trimmingCharacters(in: CharacterSet(charactersIn: "\r\n"))
        guard !trimmed.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        guard let space = trimmed.firstIndex(of: " ") else { return FtpCommand(verb: trimmed.uppercased(), argument: "") }
        return FtpCommand(verb: trimmed[..<space].uppercased(), argument: String(trimmed[trimmed.index(after: space)...]))
    }
}

struct FtpConfig {
    var user = "livephoto"
    var password: String
    var port: UInt16 = 2121
    var passivePorts: ClosedRange<UInt16> = 40000...40050
    var maxFileBytes: Int64 = 200 * 1024 * 1024
    var dataIdleSeconds: TimeInterval = 60

    static func newPassword() -> String {
        String((0..<8).map { _ in "0123456789".randomElement()! })
    }
}

enum PassiveMode { case pasv, epsv }

enum TransferResult: Equatable {
    case jpeg(bytes: Int64, sha256: String)
    case skipped(ext: String)
    case notJpeg
    case incomplete(bytes: Int64)
    case tooLarge
    case listed
}

enum FtpAction: Equatable {
    case reply(Int, String)
    case openPassive(PassiveMode)
    case receive(storedName: String, originalName: String)
    case sendList
    case close
}
