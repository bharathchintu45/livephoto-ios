import CryptoKit
import Foundation
import Network

extension NWEndpoint {
    /// "192.168.1.9" for IPv4 and IPv4-mapped IPv6, the usual text form for other IPv6.
    var ipString: String {
        guard case let .hostPort(host, _) = self else { return "" }
        switch host {
        case .ipv4(let a): return a.rawValue.map { String($0) }.joined(separator: ".")
        case .ipv6(let a):
            let b = [UInt8](a.rawValue)
            if b[0..<10].allSatisfy({ $0 == 0 }) && b[10] == 0xFF && b[11] == 0xFF {
                return b[12..<16].map { String($0) }.joined(separator: ".")
            }
            var addr = in6_addr()
            withUnsafeMutableBytes(of: &addr) { $0.copyBytes(from: b) }
            var buf = [CChar](repeating: 0, count: Int(INET6_ADDRSTRLEN))
            guard inet_ntop(AF_INET6, &addr, &buf, socklen_t(INET6_ADDRSTRLEN)) != nil else { return "" }
            return String(cString: buf)
        case .name(let name, _): return name
        @unknown default: return ""
        }
    }
}

/// One camera control connection plus its passive data connection. Everything runs on `server.queue`.
final class FtpConnection {
    private enum Pending { case receive(storedName: String, originalName: String), list }

    private final class Receiving {
        let storedName: String
        let originalName: String
        let fileURL: URL
        let handle: FileHandle?        // nil for skipped extensions: accepted, never written
        var hasher = SHA256()
        var size: Int64 = 0
        var head = Data()
        var tail = Data()
        var idle: DispatchWorkItem?

        init(storedName: String, originalName: String, fileURL: URL, handle: FileHandle?) {
            self.storedName = storedName
            self.originalName = originalName
            self.fileURL = fileURL
            self.handle = handle
        }
    }

    private unowned let server: FtpServer
    private let control: NWConnection
    private let config: FtpConfig
    private let clientIP: String
    private let session: FtpSession
    private var lineBuffer = Data()
    private var passive: NWListener?
    private var data: NWConnection?
    private var pending: Pending?
    private var rx: Receiving?
    private var closed = false

    init(server: FtpServer, control: NWConnection, config: FtpConfig, clientIP: String) {
        self.server = server
        self.control = control
        self.config = config
        self.clientIP = clientIP
        session = FtpSession(config: config, clientIP: clientIP)
    }

    func start() {
        control.stateUpdateHandler = { [weak self] st in
            switch st {
            case .failed, .cancelled: self?.close()
            default: break
            }
        }
        control.start(queue: server.queue)
        perform(session.greeting())
        readControl()
    }

    func close() {
        guard !closed else { return }
        closed = true
        if let r = rx { finishReceive(r, tooLarge: false) }
        passive?.cancel()
        data?.cancel()
        control.cancel()
        server.connectionClosed(self)
    }

    // MARK: control

    private func readControl() {
        control.receive(minimumIncompleteLength: 1, maximumLength: 8192) { [weak self] bytes, _, isComplete, error in
            guard let self, !self.closed else { return }
            if let bytes { self.lineBuffer.append(bytes) }
            while let nl = self.lineBuffer.firstIndex(of: 0x0A) {
                let line = String(decoding: self.lineBuffer[self.lineBuffer.startIndex..<nl], as: UTF8.self)
                self.lineBuffer.removeSubrange(self.lineBuffer.startIndex...nl)
                if let cmd = FtpCommand.parse(line) { self.perform(self.session.handle(cmd)) }
                if self.closed { return }
            }
            if self.lineBuffer.count > 8192 {           // no newline in 8 KB: not a camera
                SpikeLog.shared.add("ftp", "\(self.clientIP) sent an over-long line, closing")
                return self.close()
            }
            if isComplete || error != nil { return self.close() }
            self.readControl()
        }
    }

    private func perform(_ actions: [FtpAction]) {
        for action in actions {
            switch action {
            case let .reply(code, text):
                control.send(content: Data(FtpReplies.format(code, text).utf8), completion: .contentProcessed { _ in })
            case .openPassive:
                openPassive(attempt: 0)
            case let .receive(storedName, originalName):
                pending = .receive(storedName: storedName, originalName: originalName)
                startTransferIfReady()
            case .sendList:
                pending = .list
                startTransferIfReady()
            case .close:
                control.send(content: nil, contentContext: .finalMessage, isComplete: true,
                             completion: .contentProcessed { [weak self] _ in self?.close() })
            }
        }
    }

    // MARK: passive data connection

    private func openPassive(attempt: Int) {
        passive?.cancel()
        passive = nil
        data?.cancel()
        data = nil
        pending = nil       // a STOR whose data connection never came must not name the next one
        let range = config.passivePorts
        guard attempt < range.count else {
            SpikeLog.shared.add("ftp", "\(clientIP) no free data port in \(range.lowerBound)-\(range.upperBound)")
            return perform([.reply(425, "No free data port")])
        }
        let port = server.takePassivePort(range)
        guard let l = try? NWListener(using: .ftp(), on: NWEndpoint.Port(rawValue: port)!) else {
            return openPassive(attempt: attempt + 1)
        }
        passive = l
        l.newConnectionHandler = { [weak self] c in self?.acceptData(c) }
        l.stateUpdateHandler = { [weak self] st in
            guard let self, self.passive === l else { return }
            switch st {
            case .ready:
                self.perform(self.session.passiveOpened(serverIP: self.control.currentPath?.localEndpoint?.ipString ?? "", port: port))
            case .failed, .waiting:
                l.cancel()
                self.passive = nil
                self.openPassive(attempt: attempt + 1)
            default: break
            }
        }
        l.start(queue: server.queue)
    }

    private func acceptData(_ c: NWConnection) {
        let ip = c.endpoint.ipString
        guard data == nil, ip == clientIP else {
            SpikeLog.shared.add("ftp", "refused data connection from \(ip)")
            return c.cancel()
        }
        data = c
        c.start(queue: server.queue)
        startTransferIfReady()
    }

    private func startTransferIfReady() {
        guard let c = data, let p = pending else { return }
        pending = nil
        switch p {
        case .list:
            c.send(content: nil, contentContext: .finalMessage, isComplete: true,
                   completion: .contentProcessed { [weak self] _ in self?.endTransfer(.listed) })
        case let .receive(storedName, originalName):
            let url = server.receivingDir.appendingPathComponent(storedName)
            let ext = (originalName as NSString).pathExtension.lowercased()
            var handle: FileHandle?
            if !JpegCheck.skippedExtensions.contains(ext) {
                FileManager.default.createFile(atPath: url.path, contents: nil)
                handle = try? FileHandle(forWritingTo: url)
                if handle == nil {
                    SpikeLog.shared.add("ftp", "\(clientIP) could not create \(storedName)")
                    return endTransfer(.incomplete(bytes: 0))
                }
            }
            let r = Receiving(storedName: storedName, originalName: originalName, fileURL: url, handle: handle)
            rx = r
            receiveData(c, r)
        }
    }

    /// Gives up on a transfer that sends nothing for too long.
    private func watchForStall(_ r: Receiving) {
        r.idle?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.rx === r else { return }
            SpikeLog.shared.add("ftp", "\(self.clientIP) no data for \(Int(self.config.dataIdleSeconds)) s, giving up")
            self.finishReceive(r, tooLarge: false)
        }
        r.idle = work
        server.queue.asyncAfter(deadline: .now() + config.dataIdleSeconds, execute: work)
    }

    private func receiveData(_ c: NWConnection, _ r: Receiving) {
        watchForStall(r)
        c.receive(minimumIncompleteLength: 1, maximumLength: 256 * 1024) { [weak self] bytes, _, isComplete, error in
            guard let self, self.rx === r else { return }
            if let bytes, !bytes.isEmpty {
                r.size += Int64(bytes.count)
                if r.handle != nil && r.size > self.config.maxFileBytes { return self.finishReceive(r, tooLarge: true) }
                do { try r.handle?.write(contentsOf: bytes) } catch {
                    SpikeLog.shared.add("ftp", "\(self.clientIP) write failed: \(error)")
                    return self.finishReceive(r, tooLarge: false)
                }
                if r.handle != nil { r.hasher.update(data: bytes) }
                if r.head.count < 16 { r.head.append(bytes.prefix(16 - r.head.count)) }
                r.tail.append(bytes)
                if r.tail.count > 65536 { r.tail = Data(r.tail.suffix(65536)) }
            }
            if isComplete || error != nil { return self.finishReceive(r, tooLarge: false) }
            self.receiveData(c, r)
        }
    }

    private func finishReceive(_ r: Receiving, tooLarge: Bool) {
        rx = nil
        r.idle?.cancel()
        r.idle = nil
        try? r.handle?.close()
        let fm = FileManager.default
        let result: TransferResult
        if tooLarge {
            try? fm.removeItem(at: r.fileURL)
            result = .tooLarge
        } else {
            switch JpegCheck.classify(head: r.head, tail: r.tail, size: r.size, originalName: r.originalName) {
            case .jpeg:
                let dest = server.completeDir.appendingPathComponent(r.storedName)
                do {
                    try fm.moveItem(at: r.fileURL, to: dest)
                    let sha = r.hasher.finalize().map { String(format: "%02x", $0) }.joined()
                    server.photoReceived(ReceivedPhoto(id: UUID(), storedName: r.storedName, originalName: r.originalName,
                                                       bytes: r.size, sha256: sha, clientIP: clientIP, at: Date(), fileURL: dest))
                    result = .jpeg(bytes: r.size, sha256: sha)
                } catch {
                    SpikeLog.shared.add("ftp", "\(clientIP) could not move \(r.storedName): \(error)")
                    result = .incomplete(bytes: r.size)
                }
            case .skipped(let ext):
                result = .skipped(ext: ext)
            case .notJpeg:
                try? fm.removeItem(at: r.fileURL)
                result = .notJpeg
            case .incomplete:
                result = .incomplete(bytes: r.size)          // kept in receiving/ for the log
            }
        }
        SpikeLog.shared.add("ftp", "\(clientIP) \(r.originalName) \(r.size) bytes → \(Self.describe(result))")
        endTransfer(result)
    }

    private func endTransfer(_ result: TransferResult) {
        data?.cancel()
        data = nil
        passive?.cancel()
        passive = nil
        if !closed { perform(session.transferFinished(result)) }
    }

    private static func describe(_ r: TransferResult) -> String {
        switch r {
        case let .jpeg(_, sha): return "received sha256 \(sha.prefix(8))"
        case let .skipped(ext): return "\(ext) accepted and dropped"
        case .notJpeg: return "refused: not a JPEG"
        case .incomplete: return "incomplete, kept in receiving"
        case .tooLarge: return "refused: too large"
        case .listed: return "listed"
        }
    }
}
