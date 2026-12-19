import Combine
import UIKit

struct UploadItem: Codable, Identifiable {
    let id: String              // photoId
    let filename: String
    let queuedAt: Date
    var finishedAt: Date?
    var httpStatus: Int?
    var appStateAtFinish: String?
    var completeStatus: String?
}

/// PUTs files with a background URLSession, so iOS finishes them while the app is suspended.
/// Delegate callbacks arrive on the main queue. Never logs a presigned URL.
final class BackgroundUploader: NSObject, ObservableObject, URLSessionTaskDelegate {
    static let shared = BackgroundUploader()
    private static let defaultsKey = "uploadItems"

    @Published private(set) var items: [UploadItem]
    var backgroundCompletion: (() -> Void)?
    private var session: URLSession!

    private override init() {
        let saved = UserDefaults.standard.data(forKey: Self.defaultsKey)
        items = saved.flatMap { try? JSONDecoder().decode([UploadItem].self, from: $0) } ?? []
        super.init()
        let config = URLSessionConfiguration.background(withIdentifier: "com.liveshot.bridge.spike.upload")
        config.isDiscretionary = false
        config.sessionSendsLaunchEvents = true
        session = URLSession(configuration: config, delegate: self, delegateQueue: .main)
    }

    func enqueue(fileURL: URL, photoId: String, url: URL, headers: [String: String]) {
        var request = URLRequest(url: url)
        request.httpMethod = "PUT"
        headers.forEach { request.setValue($0.value, forHTTPHeaderField: $0.key) }
        let task = session.uploadTask(with: request, fromFile: fileURL)
        task.taskDescription = photoId
        items.removeAll { $0.id == photoId }
        items.append(UploadItem(id: photoId, filename: fileURL.lastPathComponent, queuedAt: Date()))
        save()
        task.resume()
    }

    func setCompleteStatus(_ status: String, for photoId: String) {
        guard let i = items.firstIndex(where: { $0.id == photoId }) else { return }
        items[i].completeStatus = status
        save()
    }

    /// The time the upload really ended; the completion below may be delivered much later.
    func urlSession(_ session: URLSession, task: URLSessionTask, didFinishCollecting metrics: URLSessionTaskMetrics) {
        guard let i = items.firstIndex(where: { $0.id == task.taskDescription }) else { return }
        items[i].finishedAt = metrics.taskInterval.end
        save()
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        let photoId = task.taskDescription ?? ""
        let status = (task.response as? HTTPURLResponse)?.statusCode
        let state = UIApplication.shared.applicationState.name
        var sent = "?"
        if let i = items.firstIndex(where: { $0.id == photoId }) {
            let ended = items[i].finishedAt ?? Date()
            items[i].finishedAt = ended
            sent = ISO8601DateFormatter().string(from: ended)
            items[i].httpStatus = status
            items[i].appStateAtFinish = state
            save()
        }
        // Only the error code: a URLError's description would carry the presigned URL.
        let failure = error.map { " error=\(($0 as NSError).code)" } ?? ""
        SpikeLog.shared.add("upload", "\(photoId.prefix(8)) finished status=\(status ?? 0) sentAt=\(sent) appState=\(state)\(failure)")
    }

    func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        DispatchQueue.main.async {
            SpikeLog.shared.add("upload", "all background uploads delivered")
            self.backgroundCompletion?()
            self.backgroundCompletion = nil
        }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(items) {
            UserDefaults.standard.set(data, forKey: Self.defaultsKey)
        }
    }
}
