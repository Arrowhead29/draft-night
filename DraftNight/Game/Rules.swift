import Foundation
import JavaScriptCore

/// Runs the game's rules, which live in `rules.js.txt`. Use it from the main queue only.
final class Rules {
    private let js: JSContext
    private let draft: JSValue

    init?(script: String, topics: String) {
        guard let js = JSContext() else { return nil }
        js.exceptionHandler = { _, error in print("rules: \(error?.toString() ?? "unknown error")") }
        js.evaluateScript(script)
        // Everything crosses over as text, so nothing anyone types is ever run as code.
        js.evaluateScript("""
        Object.assign(Draft, {
          handleText: (key, text, now) => JSON.stringify(Draft.handle(key, JSON.parse(text), now)),
          viewText: (key, now) => JSON.stringify(Draft.view(key, now)),
          eventsText: () => JSON.stringify(Draft.events()),
          topicsText: text => JSON.stringify(Draft.topics(text ? JSON.parse(text) : null)),
          versionNow: () => Draft.version
        });
        """)
        guard let draft = js.objectForKeyedSubscript("Draft"), draft.isObject else { return nil }
        self.js = js
        self.draft = draft
        call("topicsText", topics)
    }

    private var now: Double { Date().timeIntervalSince1970 * 1000 }

    @discardableResult
    private func call(_ name: String, _ arguments: Any...) -> JSValue? {
        let value = draft.invokeMethod(name, withArguments: arguments)
        return value?.isUndefined == false ? value : nil
    }

    var version: Int { Int(call("versionNow")?.toInt32() ?? 0) }

    /// The names of the ready-made topics.
    var topics: [String] {
        guard let text = call("topicsText", "")?.toString() else { return [] }
        return (try? JSONDecoder().decode([String].self, from: Data(text.utf8))) ?? []
    }

    /// `key` is a phone's own secret, or "host" for the app itself. Returns the answer as JSON.
    func handle(_ key: String, _ message: Data) -> Data {
        let answer = call("handleText", key, String(decoding: message, as: UTF8.self), now)?.toString()
        return Data((answer ?? #"{"ok":false,"why":""}"#).utf8)
    }

    func view(_ key: String) -> String { call("viewText", key, now)?.toString() ?? "{}" }

    func connected(_ key: String, _ on: Bool) { call("connected", key, on) }

    func tick() { call("tick", now) }

    /// Sounds and announcements since the last time this was asked.
    func events() -> [[String: Any]] {
        guard let text = call("eventsText")?.toString(), text != "[]" else { return [] }
        return (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [[String: Any]] ?? []
    }

    func save() -> String? { call("save")?.toString() }

    func restore(_ text: String) { call("restore", text, now) }
}
