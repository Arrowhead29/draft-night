#if DEBUG
import Foundation

/// Lets `Tools/look.py` run the draft from outside while it photographs the app in a simulator.
/// Debug builds only, and only when asked for, so nothing like it reaches TestFlight.
enum TestDoors {
    static func open(on host: GameHost) {
        guard ProcessInfo.processInfo.environment["DRAFT_TEST"] != nil else { return }
        host.extra = { [weak host] request in
            guard let host else { return nil }
            switch (request.method, request.path) {
            case ("GET", "/state"):
                return .init(body: Data(host.rules.view(request.query["key"] ?? "host").utf8))
            case ("POST", "/host"):
                guard let message = (try? JSONSerialization.jsonObject(with: request.body)) as? [String: Any] else { return .init(status: 400) }
                return .init(body: host.handle("host", message))
            default:
                return nil
            }
        }
    }
}
#endif
