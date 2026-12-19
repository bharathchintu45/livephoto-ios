import Combine
import Foundation
import ImageCaptureCore

/// Answers design 6.10's USB questions (Q1-Q5) by logging what ImageCaptureCore does with a real camera.
final class UsbProbe: NSObject, ObservableObject {
    @Published var cameraName: String?
    @Published var catalogCount = 0
    @Published var newWhileConnected = 0
    @Published var lines: [String] = []

    private let browser = ICDeviceBrowser()
    private var camera: ICCameraDevice?
    private var catalogReady = false

    func start() {
        stop()
        catalogCount = 0
        newWhileConnected = 0
        browser.delegate = self
        let bits = ICDeviceTypeMask.camera.rawValue | ICDeviceLocationTypeMask.local.rawValue
        if let mask = ICDeviceTypeMask(rawValue: bits) { browser.browsedDeviceTypeMask = mask }
        browser.requestContentsAuthorization { [weak self] contents in
            self?.log("contents authorization: \(contents.rawValue)")
            DispatchQueue.main.async {
                self?.browser.requestControlAuthorization { control in
                    self?.log("control authorization: \(control.rawValue)")
                    DispatchQueue.main.async {
                        self?.browser.start()
                        self?.log("browsing for cameras")
                    }
                }
            }
        }
    }

    func stop() {
        if browser.isBrowsing { browser.stop() }
        camera?.requestCloseSession()
        forget()
    }

    func downloadNewest() {
        guard let file = newestFiles(1).first else { return log("Q3 nothing to download") }
        let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("usb")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let original = file.name ?? "photo.jpg"
        let name = "\(Int(Date().timeIntervalSince1970))-\(original)"
        log("Q3 downloading \(original)")
        _ = file.requestDownload(options: [.downloadsDirectoryURL: folder, .saveAsFilename: name, .overwrite: true]) { [weak self] saved, error in
            if let error {
                self?.log("Q3 download failed: \(error)")
                return
            }
            guard let data = try? Data(contentsOf: folder.appendingPathComponent(saved ?? name)) else {
                self?.log("Q3 download reported ok but the file cannot be read")
                return
            }
            let kind = JpegCheck.classify(head: data.prefix(16), tail: data.suffix(65536), size: Int64(data.count), originalName: original)
            self?.log("Q3 downloaded \(data.count) bytes, check: \(kind)")
        }
    }

    func sendGetDeviceInfo() {
        guard let camera else { return log("Q5 no camera") }
        log("Q5 sending GetDeviceInfo")
        camera.requestSendPTPCommand(PtpCommand.getDeviceInfo(transactionId: 1), outData: nil) { [weak self] data, response, error in
            if let error { self?.log("Q5 PTP error: \(error)") }
            let code = PtpCommand.responseCode(response).map { String(format: "0x%04X", $0) } ?? "none"
            self?.log("Q5 PTP response code \(code), response \(response.count) bytes, data \(data.count) bytes")
        }
    }

    private func forget() {
        camera = nil
        catalogReady = false
        cameraName = nil
    }

    private func newestFiles(_ count: Int) -> [ICCameraFile] {
        let files = (camera?.mediaFiles ?? []).compactMap { $0 as? ICCameraFile }
        let sorted = files.sorted { ($0.creationDate ?? .distantPast) > ($1.creationDate ?? .distantPast) }
        return Array(sorted.prefix(count))
    }

    private func log(_ text: String) {
        SpikeLog.shared.add("usb", text)
        let line = SpikeLog.redact(text)
        onMain {
            self.lines.append(line)
            if self.lines.count > 200 { self.lines.removeFirst(self.lines.count - 200) }
        }
    }

    private func onMain(_ work: @escaping () -> Void) {
        if Thread.isMainThread { work() } else { DispatchQueue.main.async(execute: work) }
    }
}

extension UsbProbe: ICDeviceBrowserDelegate {
    func deviceBrowser(_ browser: ICDeviceBrowser, didAdd device: ICDevice, moreComing: Bool) {
        onMain {
            self.log("Q1 device: \(device.name ?? "?") kind=\(device.productKind ?? "?") transport=\(device.transportType ?? "?")")
            guard let found = device as? ICCameraDevice, self.camera == nil else { return }
            self.camera = found
            self.catalogReady = false
            self.cameraName = found.name
            found.delegate = self
            found.requestOpenSession(options: nil) { [weak self] error in
                self?.log("Q1 open session: \(error.map { "\($0)" } ?? "ok")")
            }
        }
    }

    func deviceBrowser(_ browser: ICDeviceBrowser, didRemove device: ICDevice, moreGoing: Bool) {
        onMain {
            self.log("device removed: \(device.name ?? "?")")
            if device === self.camera { self.forget() }
        }
    }
}

extension UsbProbe: ICCameraDeviceDelegate {
    func device(_ device: ICDevice, didOpenSessionWithError error: (any Error)?) {
        log("session opened: \(error.map { "\($0)" } ?? "ok")")
    }

    func device(_ device: ICDevice, didCloseSessionWithError error: (any Error)?) {
        log("session closed: \(error.map { "\($0)" } ?? "ok")")
    }

    func didRemove(_ device: ICDevice) {
        log("camera unplugged")
    }

    func deviceDidBecomeReady(withCompleteContentCatalog device: ICCameraDevice) {
        onMain {
            self.catalogReady = true
            self.catalogCount = (device.mediaFiles ?? []).count
            self.log("Q3 catalog ready: \(self.catalogCount) media files")
            let protected = (device.mediaFiles ?? []).filter { $0.isLocked }.count
            self.log("Q4 protected files on card: \(protected) of \(self.catalogCount)")
            for file in self.newestFiles(5) {
                let date = file.creationDate.map { ISO8601DateFormatter().string(from: $0) } ?? "no date"
                self.log("Q3 \(file.name ?? "?") \(file.fileSize) bytes \(date) \(file.uti ?? "?")")
                self.log("Q4 \(file.name ?? "?") isLocked=\(file.isLocked)")
            }
        }
    }

    func cameraDevice(_ camera: ICCameraDevice, didAdd items: [ICCameraItem]) {
        onMain {
            guard self.catalogReady else { return }
            for case let file as ICCameraFile in items {
                self.newWhileConnected += 1
                self.log("Q2 NEW while connected: \(file.name ?? "?") \(file.fileSize) bytes")
            }
        }
    }

    func cameraDevice(_ camera: ICCameraDevice, didReceivePTPEvent eventData: Data) {
        let code = PtpCommand.responseCode(eventData).map { String(format: "0x%04X", $0) } ?? "none"
        log("Q2 PTP event \(code)")
    }

    func cameraDevice(_ camera: ICCameraDevice, didRemove items: [ICCameraItem]) {}
    func cameraDevice(_ camera: ICCameraDevice, didRenameItems items: [ICCameraItem]) {}
    func cameraDevice(_ camera: ICCameraDevice, didReceiveThumbnail thumbnail: CGImage?, for item: ICCameraItem, error: (any Error)?) {}
    func cameraDevice(_ camera: ICCameraDevice, didReceiveMetadata metadata: [AnyHashable: Any]?, for item: ICCameraItem, error: (any Error)?) {}
    func cameraDeviceDidChangeCapability(_ camera: ICCameraDevice) {}
    func cameraDeviceDidEnableAccessRestriction(_ device: ICDevice) { log("camera access restricted") }
    func cameraDeviceDidRemoveAccessRestriction(_ device: ICDevice) { log("camera access allowed") }
}
