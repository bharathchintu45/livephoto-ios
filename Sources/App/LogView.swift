import SwiftUI

struct LogView: View {
    @ObservedObject private var log = SpikeLog.shared

    var body: some View {
        NavigationStack {
            List(Array(log.lines.enumerated().reversed()), id: \.offset) { item in
                Text(item.element).font(.caption.monospaced())
            }
            .navigationTitle("Log")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Clear log", role: .destructive) { log.clear() } }
                ToolbarItem(placement: .topBarTrailing) { ShareLink("Share log", item: log.fileURL) }
            }
        }
    }
}
