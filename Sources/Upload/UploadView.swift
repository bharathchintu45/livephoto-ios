import CryptoKit
import SwiftUI

struct UploadView: View {
    private struct Prepared {
        let fileURL: URL
        let photoId: String
        let url: URL
        let headers: [String: String]
    }

    @ObservedObject private var uploader = BackgroundUploader.shared
    @AppStorage("uploadEventId") private var preparedEventId = ""
    @State private var email = ""
    @State private var password = ""
    @State private var auth: AuthSession?
    @State private var events: [EventSummary] = []
    @State private var eventId = ""
    @State private var prepared: [Prepared] = []
    @State private var message = ""
    @State private var busy = false

    var body: some View {
        NavigationStack {
            List {
                Section("Account") {
                    TextField("Email", text: $email)
                        .textInputAutocapitalization(.never)
                        .keyboardType(.emailAddress)
                        .autocorrectionDisabled()
                    SecureField("Password", text: $password)
                    Button("Sign in") { run { try await signIn() } }
                        .disabled(email.isEmpty || password.isEmpty || busy)
                }
                Section("Test") {
                    Picker("Event", selection: $eventId) {
                        ForEach(events) { event in Text("\(event.name) (\(event.status))").tag(event.id) }
                    }
                    Button("Prepare 10 test photos") { run { try await prepare() } }
                        .disabled(auth == nil || eventId.isEmpty || busy)
                    Button("Start background uploads (\(prepared.count))") { start() }
                        .disabled(prepared.isEmpty || busy)
                    Text("Now switch Keep-alive OFF, lock the iPad, wait 10 minutes, then unlock.").font(.footnote)
                    Button("Complete finished") { run { try await complete() } }
                        .disabled(auth == nil || busy)
                    if !message.isEmpty { Text(message).font(.footnote) }
                }
                Section("Uploads") {
                    ForEach(uploader.items.reversed()) { item in
                        VStack(alignment: .leading) {
                            Text(item.filename)
                            Text("queued \(time(item.queuedAt)) · sent \(item.finishedAt.map { time($0) } ?? "–")")
                            Text("HTTP \(item.httpStatus.map { String($0) } ?? "–") · app \(item.appStateAtFinish ?? "–") · complete \(item.completeStatus ?? "–")")
                        }
                        .font(.caption.monospaced())
                    }
                }
            }
            .navigationTitle("Upload")
        }
    }

    private func time(_ date: Date) -> String { date.formatted(date: .omitted, time: .standard) }

    private func run(_ work: @escaping @MainActor () async throws -> Void) {
        busy = true
        message = ""
        Task { @MainActor in
            do {
                try await work()
            } catch {
                message = "\(error)"
                SpikeLog.shared.add("upload", "failed: \(error)")
            }
            busy = false
        }
    }

    @MainActor
    private func signIn() async throws {
        let session = try await AuthClient().signIn(email: email, password: password)
        password = ""
        auth = session
        events = try await ApiClient(session: session).events()
        eventId = events.first?.id ?? ""
        message = "Signed in, \(events.count) events"
        SpikeLog.shared.add("upload", message)
    }

    @MainActor
    private func prepare() async throws {
        guard let auth else { return }
        let api = ApiClient(session: auth)
        let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("uploads")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let stamp = Int(Date().timeIntervalSince1970)
        var files: [PresignFile] = []
        for i in 1...10 {
            message = "Making photo \(i) of 10"
            let data = await Task.detached { TestImage.make(index: i) }.value
            let name = "phase0-\(stamp)-\(i).jpg"
            try data.write(to: folder.appendingPathComponent(name))
            let sha = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
            files.append(PresignFile(clientId: name, filename: name, sizeBytes: Int64(data.count),
                                     mimeType: "image/jpeg", checksumSha256: sha))
        }
        let session = try await api.createUploadSession(eventId: eventId)
        let results = try await api.presign(eventId: eventId, uploadSessionId: session, files: files)
        prepared = results.compactMap { result in
            guard case let .upload(clientId, photoId, url, headers) = result else { return nil }
            return Prepared(fileURL: folder.appendingPathComponent(clientId), photoId: photoId, url: url, headers: headers)
        }
        preparedEventId = eventId
        message = "Prepared \(prepared.count) of \(results.count)"
        SpikeLog.shared.add("upload", message)
    }

    private func start() {
        for p in prepared {
            uploader.enqueue(fileURL: p.fileURL, photoId: p.photoId, url: p.url, headers: p.headers)
        }
        SpikeLog.shared.add("upload", "started \(prepared.count) background uploads")
        prepared = []
    }

    @MainActor
    private func complete() async throws {
        guard let auth, !preparedEventId.isEmpty else { return }
        let ids = uploader.items.filter { $0.httpStatus == 200 && $0.completeStatus == nil }.prefix(50).map(\.id)
        guard !ids.isEmpty else {
            message = "Nothing to complete"
            return
        }
        let results = try await ApiClient(session: auth).complete(eventId: preparedEventId, photoIds: ids)
        results.forEach { uploader.setCompleteStatus($0.status, for: $0.photoId) }
        message = "Complete: " + results.map(\.status).joined(separator: ", ")
        SpikeLog.shared.add("upload", message)
    }
}
