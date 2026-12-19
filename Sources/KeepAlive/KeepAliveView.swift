import SwiftUI

struct KeepAliveView: View {
    @ObservedObject private var keepAlive = KeepAlive.shared

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Toggle("Keep receiving when locked", isOn: Binding(
                        get: { keepAlive.running },
                        set: { $0 ? keepAlive.start() : keepAlive.stop() }))
                }
                Section("Heartbeat, every 30 s") {
                    LabeledContent("Beats", value: "\(keepAlive.beats)")
                    LabeledContent("Last beat", value: keepAlive.lastBeat?.formatted(date: .omitted, time: .standard) ?? "–")
                    LabeledContent("Longest gap", value: "\(Int(keepAlive.longestGap)) s")
                        .foregroundStyle(keepAlive.longestGap > 60 ? Color.red : Color.primary)
                }
                Section("The test") {
                    Text("1. FTP tab: Start receiving.")
                    Text("2. Switch this on, then lock the iPad.")
                    Text("3. Shoot a few photos every 10 minutes for 2 hours.")
                    Text("4. At 1 hour, take a FaceTime call.")
                    Text("5. Unlock and share the log.")
                }
            }
            .navigationTitle("Keep-alive")
        }
    }
}
