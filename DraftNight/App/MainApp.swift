import SwiftUI

@main
struct MainApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup {
            HomeView()
                .tint(.accentColor)
                // iOS 27: lets the app put its own picture on a connected TV or monitor.
                .background {
                    TVRegistration()
                        .frame(width: 0, height: 0)
                        .allowsHitTesting(false)
                }
        }
    }
}

/// The app's name and version, as set in the Xcode project.
enum AppInfo {
    static var name: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "App"
    }

    static var version: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return "\(version) (\(build))"
    }
}

/// App-wide preferences. SettingsView binds to the same keys with @AppStorage.
enum AppSettings {
    static let hapticsKey = "hapticsEnabled"
    static let soundsKey = "soundsEnabled"
    static let announcerKey = "announcerEnabled"

    static var haptics: Bool { bool(hapticsKey, default: true) }
    static var sounds: Bool { bool(soundsKey, default: true) }
    static var announcer: Bool { bool(announcerKey, default: true) }

    private static func bool(_ key: String, default value: Bool) -> Bool {
        UserDefaults.standard.object(forKey: key) as? Bool ?? value
    }
}
