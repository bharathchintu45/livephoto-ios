import SwiftUI
import UIKit

@main
struct SpikeApp: App {
    init() {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        SpikeLog.shared.add("app", "app started \(version) \(Self.deviceModel()) iOS \(UIDevice.current.systemVersion)")
        for (name, text) in [
            (UIApplication.didEnterBackgroundNotification, "entered background"),
            (UIApplication.willEnterForegroundNotification, "entering foreground"),
            (UIApplication.protectedDataWillBecomeUnavailableNotification, "screen locked"),
            (UIApplication.protectedDataDidBecomeAvailableNotification, "screen unlocked"),
        ] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { _ in
                SpikeLog.shared.add("app", text)
            }
        }
    }

    var body: some Scene {
        WindowGroup {
            TabView {
                FtpView().tabItem { Label("FTP", systemImage: "wifi") }
                KeepAliveView().tabItem { Label("Keep-alive", systemImage: "lock") }
                Text("Upload test").tabItem { Label("Upload", systemImage: "icloud.and.arrow.up") }
                Text("USB test").tabItem { Label("USB", systemImage: "cable.connector") }
                LogView().tabItem { Label("Log", systemImage: "doc.text") }
            }
        }
    }

    /// Hardware name such as "iPad13,1" (UIDevice only says "iPad").
    static func deviceModel() -> String {
        var info = utsname()
        uname(&info)
        return withUnsafeBytes(of: &info.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
    }
}
