import Foundation

enum FtpReplies {
    /// "200 OK\r\n"; a text with "\n" becomes an RFC 959 multi-line reply.
    static func format(_ code: Int, _ text: String) -> String {
        let lines = text.components(separatedBy: "\n")
        guard lines.count > 1, let first = lines.first, let last = lines.last else { return "\(code) \(text)\r\n" }
        let middle = lines.dropFirst().dropLast().map { "\($0)\r\n" }.joined()
        return "\(code)-\(first)\r\n\(middle)\(code) \(last)\r\n"
    }

    static func pasv(ip: String, port: UInt16) -> String {
        "Entering Passive Mode (\(ip.replacingOccurrences(of: ".", with: ",")),\(port / 256),\(port % 256))"
    }

    static func epsv(port: UInt16) -> String {
        "Entering Extended Passive Mode (|||\(port)|)"
    }
}
