import Observation
import SwiftUI
import UIKit

/// Puts any SwiftUI view full screen on a connected TV or monitor (AirPlay Screen Mirroring or
/// USB-C) while the phone keeps showing something else.
///
///     TVDisplay.shared.show { ScoreboardView(game: game) }
///     TVDisplay.shared.clear()
///
/// `isConnected` is observable, so a view can switch its layout when a TV appears.
@MainActor
@Observable
final class TVDisplay {
    static let shared = TVDisplay()

    private(set) var isConnected = false

    @ObservationIgnored private var window: UIWindow?
    @ObservationIgnored private var content = AnyView(TVIdleView())

    private var host: UIHostingController<AnyView>? { window?.rootViewController as? UIHostingController<AnyView> }

    func show<Content: View>(@ViewBuilder _ view: () -> Content) {
        content = AnyView(view())
        host?.rootView = content
    }

    /// Back to the app's name on black.
    func clear() {
        show { TVIdleView() }
    }

    fileprivate func sceneConnected(_ scene: UIWindowScene) {
        let controller = UIHostingController(rootView: content)
        controller.view.backgroundColor = .black
        let w = UIWindow(windowScene: scene)
        w.rootViewController = controller
        w.backgroundColor = .black
        w.isHidden = false
        window = w
        isConnected = true
    }

    fileprivate func sceneDisconnected() {
        window?.isHidden = true
        window = nil
        isConnected = false
    }
}

/// Scene delegate for the TV's (non-interactive) window.
final class TVSceneDelegate: UIResponder, UIWindowSceneDelegate {
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let windowScene = scene as? UIWindowScene,
              session.role == .windowExternalDisplayNonInteractive else { return }
        TVDisplay.shared.sceneConnected(windowScene)
    }

    func sceneDidDisconnect(_ scene: UIScene) {
        guard scene.session.role == .windowExternalDisplayNonInteractive else { return }
        TVDisplay.shared.sceneDisconnected()
    }
}

/// iOS 26 and earlier: the system offers the app a scene for each connected display.
/// (SwiftUI still runs the app's own window; the delegate only acts on external display scenes.)
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let config = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        config.delegateClass = TVSceneDelegate.self
        return config
    }
}

/// iOS 27 and later: the app asks for an external display scene itself.
struct TVRegistration: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> RegistrationController { RegistrationController() }
    func updateUIViewController(_ controller: RegistrationController, context: Context) {}

    final class RegistrationController: UIViewController {
        private var registration: Any?

        override func viewDidLoad() {
            super.viewDidLoad()
            view.isUserInteractionEnabled = false
            view.backgroundColor = .clear
            if #available(iOS 27.0, *) {
                let config = UISceneConfiguration(name: "External Display", sessionRole: .windowExternalDisplayNonInteractive)
                config.delegateClass = TVSceneDelegate.self
                registration = registerSceneAccessory(UISceneAccessory.externalNonInteractive(sceneConfiguration: config))
            }
        }
    }
}

/// What the TV shows until the app gives it something.
struct TVIdleView: View {
    var body: some View {
        Text(AppInfo.name)
            .font(.system(size: 56, weight: .semibold, design: .rounded))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.black)
    }
}
