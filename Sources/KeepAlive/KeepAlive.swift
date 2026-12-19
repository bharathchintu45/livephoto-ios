import AVFAudio
import Combine
import UIKit

extension UIApplication.State {
    var name: String {
        switch self {
        case .active: return "active"
        case .inactive: return "inactive"
        case .background: return "background"
        @unknown default: return "unknown"
        }
    }
}

/// Plays silence so iOS does not suspend the app with the screen locked. Main thread only.
final class KeepAlive: ObservableObject {
    static let shared = KeepAlive()

    @Published var running = false
    @Published var beats = 0
    @Published var longestGap: TimeInterval = 0
    @Published var lastBeat: Date?

    private struct PlayRefused: Error {}
    private var player: AVAudioPlayer?
    private var timer: Timer?
    private var observers: [NSObjectProtocol] = []
    private var tracker = HeartbeatTracker()

    func start() {
        guard !running else { return }
        do {
            try play()
        } catch {
            SpikeLog.shared.add("keepalive", "could not start: \(error)")
            return
        }
        UIDevice.current.isBatteryMonitoringEnabled = true
        tracker = HeartbeatTracker()
        tracker.record(Date())      // the baseline, so a suspension before the first beat still shows
        beats = 0
        longestGap = 0
        lastBeat = nil
        observe()
        let t = Timer(timeInterval: 30, repeats: true) { [weak self] _ in self?.beat() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        running = true
        SpikeLog.shared.add("keepalive", "started")
    }

    func stop() {
        guard running else { return }
        timer?.invalidate()
        timer = nil
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        observers = []
        player?.stop()
        player = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        running = false
        SpikeLog.shared.add("keepalive", "stopped after \(beats) beats, longest gap \(Int(longestGap)) s")
    }

    private func play() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback, options: .mixWithOthers)
        try session.setActive(true)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("silence.wav")
        try SilentWav.make(seconds: 1, sampleRate: 44_100).write(to: url)
        let p = try AVAudioPlayer(contentsOf: url)
        p.numberOfLoops = -1
        guard p.play() else { throw PlayRefused() }
        player = p
    }

    private func observe() {
        let center = NotificationCenter.default
        observers = [
            center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
                let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt ?? 0
                if AVAudioSession.InterruptionType(rawValue: raw) == .began {
                    let reason = note.userInfo?[AVAudioSessionInterruptionReasonKey] as? UInt ?? 0
                    SpikeLog.shared.add("keepalive", "audio interruption began, reason \(reason)")
                } else {
                    let options = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
                    let should = AVAudioSession.InterruptionOptions(rawValue: options).contains(.shouldResume)
                    self?.resume("audio interruption ended, shouldResume=\(should)")
                }
            },
            center.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: .main) { [weak self] _ in
                self?.resume("media services reset")
            },
            center.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { note in
                let reason = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt ?? 0
                SpikeLog.shared.add("keepalive", "audio route changed, reason \(reason)")
            },
        ]
    }

    /// Rebuilds the player: needed after a media services reset, harmless after an interruption.
    private func resume(_ why: String) {
        do {
            try play()
            SpikeLog.shared.add("keepalive", "\(why): playing again")
        } catch {
            SpikeLog.shared.add("keepalive", "\(why): could not play again: \(error)")
        }
    }

    private func beat() {
        let now = Date()
        let gap = tracker.last.map { now.timeIntervalSince($0) } ?? 0
        tracker.record(now)
        beats += 1
        lastBeat = now
        longestGap = tracker.longestGap
        let device = UIDevice.current
        let charging = device.batteryState == .charging || device.batteryState == .full
        var line = "beat \(beats) gap=\(Int(gap))s appState=\(UIApplication.shared.applicationState.name)"
        line += " battery=\(Int(device.batteryLevel * 100))% charging=\(charging)"
        line += " thermal=\(ProcessInfo.processInfo.thermalState.rawValue) photos=\(FtpServer.shared.received.count)"
        line += " playing=\(player?.isPlaying ?? false) ftp=\(FtpServer.shared.state)"
        SpikeLog.shared.add("keepalive", line)
    }
}
