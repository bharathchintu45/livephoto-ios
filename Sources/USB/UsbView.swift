import SwiftUI

struct UsbView: View {
    @StateObject private var probe = UsbProbe()

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button("Start") { probe.start() }
                    Button("Stop", role: .destructive) { probe.stop() }
                    Button("Download newest") { probe.downloadNewest() }.disabled(probe.cameraName == nil)
                    Button("Send PTP GetDeviceInfo") { probe.sendGetDeviceInfo() }.disabled(probe.cameraName == nil)
                    Text("USB mode PTP/MTP (Sony: MTP or PC Remote; Canon: Wi-Fi off)")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section("Camera") {
                    LabeledContent("Name", value: probe.cameraName ?? "none")
                    LabeledContent("Files on card", value: "\(probe.catalogCount)")
                    LabeledContent("New while connected", value: "\(probe.newWhileConnected)")
                }
                Section("What happened") {
                    ForEach(Array(probe.lines.enumerated().reversed()), id: \.offset) { item in
                        Text(item.element).font(.caption.monospaced())
                    }
                }
            }
            .navigationTitle("USB")
        }
    }
}
