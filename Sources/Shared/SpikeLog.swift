import Foundation
import Combine

/// One timestamped log for every test. The owner shares the file back; nothing secret may reach it.
final class SpikeLog: ObservableObject {
    static let shared = SpikeLog(directory: FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0])

    @Published private(set) var lines: [String] = []
    let fileURL: URL
    private let queue = DispatchQueue(label: "spike.log")

    private static let stamp: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        f.timeZone = TimeZone(identifier: "UTC")
        return f
    }()

    private static let rules: [(NSRegularExpression, String)] = [
        (try! NSRegularExpression(pattern: #"(https?)://([^/\s?#]+)\S*"#), "$1://$2/…"),
        (try! NSRegularExpression(pattern: #"Bearer\s+\S+"#), "Bearer [redacted]"),
        (try! NSRegularExpression(pattern: #"eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+"#), "[jwt]"),
    ]

    init(directory: URL) {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        fileURL = directory.appendingPathComponent("spike-log.txt")
    }

    func add(_ area: String, _ message: String) {
        let line = "\(Self.stamp.string(from: Date())) [\(area)] \(Self.redact(message))"
        queue.sync { append(Data((line + "\n").utf8)) }
        DispatchQueue.main.async {
            self.lines.append(line)
            if self.lines.count > 500 { self.lines.removeFirst(self.lines.count - 500) }
        }
    }

    func clear() {
        queue.sync { try? FileManager.default.removeItem(at: fileURL) }
        DispatchQueue.main.async { self.lines.removeAll() }
    }

    static func redact(_ text: String) -> String {
        rules.reduce(text) { out, rule in
            rule.0.stringByReplacingMatches(in: out, range: NSRange(out.startIndex..., in: out), withTemplate: rule.1)
        }
    }

    private func append(_ data: Data) {
        if let handle = try? FileHandle(forWritingTo: fileURL) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: data)
        } else {
            try? data.write(to: fileURL)
        }
    }
}
