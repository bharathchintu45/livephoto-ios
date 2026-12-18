import SwiftUI

struct FtpView: View {
    @ObservedObject private var server = FtpServer.shared
    @AppStorage("ftpPassword") private var password = ""
    @State private var addresses: [(label: String, ip: String)] = []
    private let defaults = FtpConfig(password: "")

    private var isRunning: Bool {
        if case .listening = server.state { return true }
        return false
    }

    private var stateLine: String {
        switch server.state {
        case .stopped: return "Stopped"
        case .listening(let port): return "Listening on port \(port)"
        case .failed(let text): return "Failed: \(text)"
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if isRunning {
                        Button("Stop", role: .destructive) { server.stop() }
                    } else {
                        Button("Start receiving") { start() }
                    }
                    Text(stateLine)
                }
                Section("Camera settings") {
                    if addresses.isEmpty { Text("No Wi-Fi or hotspot address") }
                    ForEach(addresses.indices, id: \.self) { i in Text("\(addresses[i].label): \(addresses[i].ip)") }
                    LabeledContent("Port", value: "\(defaults.port)")
                    LabeledContent("User", value: defaults.user)
                    LabeledContent("Password", value: password)
                    Button("New password") { password = FtpConfig.newPassword() }.disabled(isRunning)
                    Text("plain FTP, passive mode on, port 2121").font(.footnote).foregroundStyle(.secondary)
                }
                Section("Photos received: \(server.received.count)") {
                    ForEach(Array(server.received.suffix(10).reversed())) { p in
                        Text("\(p.originalName) · \(p.bytes / 1024) KB · \(p.at.formatted(date: .omitted, time: .standard))")
                            .font(.caption.monospaced())
                    }
                }
            }
            .navigationTitle("FTP")
            .onAppear {
                if password.isEmpty { password = FtpConfig.newPassword() }
                addresses = LocalNetwork.addresses()
            }
        }
    }

    private func start() {
        addresses = LocalNetwork.addresses()
        do {
            try server.start(FtpConfig(password: password))
        } catch {
            SpikeLog.shared.add("ftp", "could not start: \(error)")
            server.state = .failed("\(error)")
        }
    }
}
