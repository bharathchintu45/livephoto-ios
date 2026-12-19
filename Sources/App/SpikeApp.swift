import SwiftUI
import UIKit

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        _ = BackgroundUploader.shared   // reconnect to uploads iOS finished while we were not running
        return true
    }

    func application(_ application: UIApplication, handleEventsForBackgroundURLSession identifier: String,
                     completionHandler: @escaping () -> Void) {
        BackgroundUploader.shared.backgroundCompletion = completionHandler
    }
}

@main
struct SpikeApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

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
                UploadView().tabItem { Label("Upload", systemImage: "icloud.and.arrow.up") }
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
