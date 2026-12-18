import Foundation
import Network

/// A small FTP client for the loopback tests (control + one passive data connection).
final class TestFtpClient {
    enum ClientError: Error { case closed, badReply(String) }

    private final class Once { var done = false }

    private let queue = DispatchQueue(label: "test-ftp-client")
    private var control: NWConnection?
    private var data: NWConnection?
    private var buffer = Data()

    func connect(port: UInt16) async throws { control = try await open(port: port) }

    func openData(port: UInt16) async throws { data = try await open(port: port) }

    func send(_ line: String) async throws { try await write(Data((line + "\r\n").utf8), on: control!) }

    func sendData(_ bytes: Data) async throws { try await write(bytes, on: data!) }

    /// Sends FIN on the data connection, so the server sees the end of the file.
    func closeData() async throws {
        guard let d = data else { return }
        data = nil
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            d.send(content: nil, contentContext: .finalMessage, isComplete: true, completion: .contentProcessed { error in
                d.cancel()
                if let error { cont.resume(throwing: error) } else { cont.resume() }
            })
        }
    }

    func close() {
        data?.cancel()
        control?.cancel()
    }

    /// One reply; multi-line replies ("211-…" … "211 End") come back joined with "\n".
    func readReply() async throws -> (code: Int, text: String) {
        let first = try await readLine()
        guard first.count >= 4, let code = Int(first.prefix(3)) else { throw ClientError.badReply(first) }
        var lines = [first]
        if first.dropFirst(3).hasPrefix("-") {
            while true {
                let line = try await readLine()
                lines.append(line)
                if line.hasPrefix("\(code) ") { break }
            }
        }
        return (code, lines.map { String($0.dropFirst(4)) }.joined(separator: "\n"))
    }

    /// PASV, then the data port from "227 Entering Passive Mode (h1,h2,h3,h4,p1,p2)".
    func pasv() async throws -> UInt16 {
        try await send("PASV")
        let r = try await readReply()
        guard r.code == 227, let open = r.text.firstIndex(of: "("), let close = r.text.firstIndex(of: ")") else {
            throw ClientError.badReply("\(r.code) \(r.text)")
        }
        let n = r.text[r.text.index(after: open)..<close].split(separator: ",").compactMap { UInt16($0) }
        guard n.count == 6 else { throw ClientError.badReply(r.text) }
        return n[4] * 256 + n[5]
    }

    func login() async throws {
        _ = try await readReply()
        try await send("USER livephoto")
        _ = try await readReply()
        try await send("PASS 12345678")
        let r = try await readReply()
        guard r.code == 230 else { throw ClientError.badReply("\(r.code) \(r.text)") }
    }

    private func open(port: UInt16) async throws -> NWConnection {
        let c = NWConnection(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: port)!, using: .tcp)
        let once = Once()
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            c.stateUpdateHandler = { state in
                guard !once.done else { return }
                switch state {
                case .ready: once.done = true; cont.resume()
                case .failed(let e), .waiting(let e): once.done = true; c.cancel(); cont.resume(throwing: e)
                default: break
                }
            }
            c.start(queue: queue)
        }
        return c
    }

    private func write(_ bytes: Data, on c: NWConnection) async throws {
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            c.send(content: bytes, completion: .contentProcessed { error in
                if let error { cont.resume(throwing: error) } else { cont.resume() }
            })
        }
    }

    private func readLine() async throws -> String {
        while true {
            if let r = buffer.range(of: Data("\r\n".utf8)) {
                let line = String(decoding: buffer[buffer.startIndex..<r.lowerBound], as: UTF8.self)
                buffer.removeSubrange(buffer.startIndex..<r.upperBound)
                return line
            }
            buffer.append(try await receive())
        }
    }

    private func receive() async throws -> Data {
        guard let c = control else { throw ClientError.closed }
        return try await withCheckedThrowingContinuation { cont in
            c.receive(minimumIncompleteLength: 1, maximumLength: 65536) { bytes, _, _, error in
                if let error { cont.resume(throwing: error) }
                else if let bytes, !bytes.isEmpty { cont.resume(returning: bytes) }
                else { cont.resume(throwing: ClientError.closed) }
            }
        }
    }
}
