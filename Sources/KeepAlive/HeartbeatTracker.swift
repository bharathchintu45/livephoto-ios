import Foundation

/// Remembers the longest silence between heartbeats: a long one means iOS suspended the app.
struct HeartbeatTracker {
    private(set) var last: Date?
    private(set) var longestGap: TimeInterval = 0
    private(set) var count = 0

    mutating func record(_ date: Date) {
        if let last { longestGap = max(longestGap, date.timeIntervalSince(last)) }
        last = date
        count += 1
    }
}
