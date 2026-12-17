import Foundation

/// The draft itself plus the page friends join on. Use it from the main queue only.
/// `Tools/hosttest` runs this same file on a Mac, so the real server gets played on before it ships.
final class GameHost {
    let rules: Rules
    let server = WebServer()

    /// Something on screen needs to change.
    var changed: () -> Void = {}
    var happened: ([[String: Any]]) -> Void = { _ in }
    /// Extra addresses, for the test tool.
    var extra: ((WebServer.Request) -> WebServer.Response?)?

    private let files: [String: (data: Data, type: String)]
    private var sent = -1
    private var ticks = 0

    /// `folder` finds one of the app's files by name.
    init?(file: (String) -> URL?) {
        func text(_ name: String) -> String? { file(name).flatMap { try? String(contentsOf: $0, encoding: .utf8) } }
        guard let script = text("rules.js.txt"), let topics = text("topics.json"),
              let rules = Rules(script: script, topics: topics) else { return nil }
        self.rules = rules
        var files: [String: (data: Data, type: String)] = [:]
        for (path, name, type) in [("/", "phone.html", "text/html; charset=utf-8"), ("/big.woff2", "big.woff2", "font/woff2"),
                                   ("/bigitalic.woff2", "bigitalic.woff2", "font/woff2"), ("/text.woff2", "text.woff2", "font/woff2")] {
            if let url = file(name), let data = try? Data(contentsOf: url) { files[path] = (data, type) }
        }
        self.files = files

        server.lineChanged = { [weak self] key, open in
            DispatchQueue.main.async {
                guard let self else { return }
                self.rules.connected(key, open)
                // A new line needs the draft now, even if nothing changed.
                if open { self.sent = -1 }
                self.update()
            }
        }
        server.respond = { [weak self] request, reply in
            if request.method != "POST", let file = files[request.path] {
                return reply(.init(type: file.type, body: file.data, lasting: request.path != "/"))
            }
            DispatchQueue.main.async {
                guard let self else { return reply(.init(status: 404)) }
                if let response = self.extra?(request) { return reply(response) }
                guard request.method == "POST", request.path == "/do" else { return reply(.init(status: 404)) }
                reply(.init(body: self.fromPhone(request.body)))
            }
        }
    }

    /// Someone's phone did something: `{"key": "…", "msg": {…}}`.
    private func fromPhone(_ body: Data) -> Data {
        guard let outer = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any],
              let key = outer["key"] as? String, key.count >= 16, key.count <= 64,
              let message = outer["msg"] as? [String: Any] else { return Data(#"{"ok":false,"why":""}"#.utf8) }
        return handle(key, message)
    }

    @discardableResult
    func handle(_ key: String, _ message: [String: Any]) -> Data {
        guard JSONSerialization.isValidJSONObject(message), let data = try? JSONSerialization.data(withJSONObject: message) else { return Data() }
        let answer = rules.handle(key, data)
        update()
        return answer
    }

    /// Call it about ten times a second.
    func tick() {
        rules.tick()
        ticks += 1
        if ticks % 40 == 0 { if server.isListening { server.ping() } else { server.start() } }
        update()
    }

    private func update() {
        let events = rules.events()
        if !events.isEmpty { happened(events) }
        let version = rules.version
        guard version != sent else { return }
        sent = version
        server.push { rules.view($0) }
        changed()
    }
}
