import Combine
import Foundation
import Network

enum ServerState: Equatable { case stopped, listening(port: UInt16), failed(String) }

struct ReceivedPhoto: Identifiable {
    let id: UUID
    let storedName: String
    let originalName: String
    let bytes: Int64
    let sha256: String
    let clientIP: String
    let at: Date
    let fileURL: URL
}

extension NWParameters {
    /// TCP keepalive, so a camera that vanishes (dropped Wi-Fi sends no FIN) is noticed.
    static func ftp() -> NWParameters {
        let tcp = NWProtocolTCP.Options()
        tcp.enableKeepalive = true
        tcp.keepaliveIdle = 60
        tcp.keepaliveInterval = 10
        tcp.keepaliveCount = 3
        let params = NWParameters(tls: nil, tcp: tcp)
        params.allowLocalEndpointReuse = true
        return params
    }
}

/// The camera-facing FTP server. Network work runs on `queue`; @Published changes on main.
final class FtpServer: ObservableObject {
    static let shared = FtpServer(
        inbox: FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("inbox"))

    @Published var state: ServerState = .stopped
    @Published var received: [ReceivedPhoto] = []

    let queue = DispatchQueue(label: "ftp-server")
    let receivingDir: URL
    let completeDir: URL
    private var listener: NWListener?
    private var running: FtpConfig?
    private var connections: [ObjectIdentifier: FtpConnection] = [:]
    private var nextPassiveOffset = 0

    init(inbox: URL) {
        receivingDir = inbox.appendingPathComponent("receiving")
        completeDir = inbox.appendingPathComponent("complete")
        for dir in [receivingDir, completeDir] {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
    }

    /// Call from the main thread (the UI or a test), never from `queue`.
    func start(_ config: FtpConfig) throws {
        stop()
        try queue.sync {
            running = config
            nextPassiveOffset = 0
            try listen(config)
        }
        SpikeLog.shared.add("ftp", "server starting on port \(config.port)")
    }

    /// Runs on `queue`.
    private func listen(_ config: FtpConfig) throws {
        let l = try NWListener(using: .ftp(), on: NWEndpoint.Port(rawValue: config.port)!)
        l.stateUpdateHandler = { [weak self, weak l] st in
            guard let self, let l, self.listener === l else { return }
            switch st {
            case .ready:
                SpikeLog.shared.add("ftp", "listening on port \(config.port)")
                self.publish { $0.state = .listening(port: config.port) }
            case .failed(let e), .waiting(let e):
                // iOS can reclaim the socket while suspended: say so and listen again.
                SpikeLog.shared.add("ftp", "listener on \(config.port) failed: \(e), retrying in 2 s")
                self.publish { $0.state = .failed("\(e)") }
                self.restart(l)
            default: break
            }
        }
        l.newConnectionHandler = { [weak self] c in self?.accept(c, config: config) }
        listener = l
        l.start(queue: queue)
    }

    /// Runs on `queue`.
    private func restart(_ dead: NWListener) {
        dead.stateUpdateHandler = nil
        dead.cancel()
        queue.asyncAfter(deadline: .now() + 2) { [weak self] in
            guard let self, self.listener === dead, let config = self.running else { return }
            do { try self.listen(config) } catch { SpikeLog.shared.add("ftp", "could not listen again: \(error)") }
        }
    }

    /// Call from the main thread (the UI or a test), never from `queue`.
    func stop() {
        queue.sync {
            running = nil
            listener?.cancel()
            listener = nil
            let open = Array(connections.values)
            connections.removeAll()
            open.forEach { $0.close() }
        }
        publish { $0.state = .stopped }
    }

    /// The next port of the range; rotating so a just-closed port rests before reuse. Runs on `queue`.
    func takePassivePort(_ range: ClosedRange<UInt16>) -> UInt16 {
        let port = range.lowerBound + UInt16(nextPassiveOffset % range.count)
        nextPassiveOffset += 1
        return port
    }

    /// Runs on `queue`.
    func photoReceived(_ photo: ReceivedPhoto) {
        publish { $0.received.append(photo) }
    }

    /// Runs on `queue`.
    func connectionClosed(_ c: FtpConnection) {
        connections[ObjectIdentifier(c)] = nil
    }

    private func accept(_ c: NWConnection, config: FtpConfig) {
        let ip = c.endpoint.ipString
        guard LocalNetwork.isLocalPeer(ip) else {
            SpikeLog.shared.add("ftp", "refused \(ip): not on the local network")
            c.start(queue: queue)
            c.send(content: Data(FtpReplies.format(421, "Local network only").utf8), contentContext: .finalMessage,
                   isComplete: true, completion: .contentProcessed { _ in c.cancel() })
            return
        }
        SpikeLog.shared.add("ftp", "camera connected from \(ip)")
        let conn = FtpConnection(server: self, control: c, config: config, clientIP: ip)
        connections[ObjectIdentifier(conn)] = conn
        conn.start()
    }

    private func publish(_ change: @escaping (FtpServer) -> Void) {
        if Thread.isMainThread { change(self) } else { DispatchQueue.main.async { change(self) } }
    }
}
