import SwiftUI
import WebKit

/// The two web pages the app shows itself: the broadcast on the TV, and this phone's own copy of
/// the page friends play on. Both get the draft pushed to them, like everyone else's phone.
@MainActor
final class Pages: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
    static let shared = Pages()

    enum Page: String {
        case tv, phone
    }

    var phoneKey = ""
    var act: ([String: Any]) -> Data = { _ in Data() }
    var current: (Page) -> String = { _ in "{}" }

    private var views: [Page: WKWebView] = [:]
    private var ready: Set<Page> = []
    private var room = "'', ''"

    /// Opens this phone's page while everyone's still in the room, so it's there when the draft starts.
    func warmUp() {
        if views[.phone] == nil { _ = make(.phone) }
    }

    /// The phone's page stays open between drafts. The TV's comes and goes with the TV.
    fileprivate func view(for page: Page) -> WKWebView {
        if page == .phone, let view = views[.phone] { return view }
        return make(page)
    }

    private func make(_ page: Page) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.userContentController.add(self, name: "game")
        if page == .phone {
            config.userContentController.addUserScript(WKUserScript(
                source: "window.KEY = '\(phoneKey)'; window.HOST = true", injectionTime: .atDocumentStart, forMainFrameOnly: true))
        }
        // A real size from the start, so a page that's warming up has its layout ready.
        let view = WKWebView(frame: CGRect(x: 0, y: 0, width: 420, height: 720), configuration: config)
        view.navigationDelegate = self
        view.isOpaque = false
        view.backgroundColor = .clear
        view.scrollView.backgroundColor = .clear
        view.scrollView.contentInsetAdjustmentBehavior = .never
        view.scrollView.keyboardDismissMode = .interactive
        view.scrollView.isScrollEnabled = page == .phone
        view.allowsLinkPreview = false
        #if DEBUG
        view.isInspectable = true
        #endif
        views[page] = view
        load(page)
        return view
    }

    private func load(_ page: Page) {
        ready.remove(page)
        guard let file = Bundle.main.url(forResource: page.rawValue, withExtension: "html") else { return }
        views[page]?.loadFileURL(file, allowingReadAccessTo: file.deletingLastPathComponent())
    }

    /// Shows everyone's latest on both pages.
    func push() {
        for page in ready { push(to: page) }
    }

    private func push(to page: Page) {
        views[page]?.evaluateJavaScript("DN.state(\(current(page)))", completionHandler: nil)
    }

    func setRoom(qrCode: Data?, address: String?) {
        room = "'\(qrCode.map { "data:image/png;base64,\($0.base64EncodedString())" } ?? "")', '\(address ?? "")'"
        if ready.contains(.tv) { views[.tv]?.evaluateJavaScript("DN.room(\(room))", completionHandler: nil) }
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any], let type = body["t"] as? String,
              let page = views.first(where: { $0.value === message.webView })?.key else { return }
        switch type {
        case "ready":
            ready.insert(page)
            if page == .tv { views[.tv]?.evaluateJavaScript("DN.room(\(room))", completionHandler: nil) }
            push(to: page)
        case "do":
            guard page == .phone, let id = body["id"] as? Int, let message = body["msg"] as? [String: Any] else { return }
            let answer = String(decoding: act(message), as: UTF8.self)
            views[page]?.evaluateJavaScript("DN.reply(\(id), \(answer.isEmpty ? "{ok:false}" : answer))", completionHandler: nil)
        case "share":
            // The final board as a picture, made by the page, handed to the share sheet with a proper name.
            guard page == .phone, let url = body["png"] as? String, let comma = url.firstIndex(of: ","),
                  let data = Data(base64Encoded: String(url[url.index(after: comma)...])) else { return }
            let name = (body["name"] as? String).map { $0.replacingOccurrences(of: "/", with: " ") } ?? "Draft Night.png"
            let file = FileManager.default.temporaryDirectory.appending(path: name)
            guard (try? data.write(to: file)) != nil, let view = message.webView else { return }
            var top = view.window?.rootViewController
            while let next = top?.presentedViewController { top = next }
            let sheet = UIActivityViewController(activityItems: [file], applicationActivities: nil)
            sheet.popoverPresentationController?.sourceView = view
            sheet.popoverPresentationController?.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.maxY - 80, width: 1, height: 1)
            top?.present(sheet, animated: true)
        case "haptic":
            Haptics.shared.play(body["k"] as? String == "turn" ? .press : .key)
        default:
            break
        }
    }

    /// iOS can shut a page down to free memory. Open it again if it does.
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        if let page = views.first(where: { $0.value === webView })?.key { load(page) }
    }

    fileprivate func gone(_ view: WKWebView) {
        guard views[.phone] !== view else { return }
        view.configuration.userContentController.removeScriptMessageHandler(forName: "game")
        for (page, other) in views where other === view {
            views[page] = nil
            ready.remove(page)
        }
    }
}

struct WebScreen: UIViewRepresentable {
    let page: Pages.Page

    /// Holds the page, which can outlive this view.
    final class Frame: UIView {
        override func layoutSubviews() {
            super.layoutSubviews()
            for view in subviews { view.frame = bounds }
        }
    }

    func makeUIView(context: Context) -> Frame {
        let frame = Frame()
        frame.addSubview(Pages.shared.view(for: page))
        return frame
    }

    func updateUIView(_ frame: Frame, context: Context) {}

    static func dismantleUIView(_ frame: Frame, coordinator: ()) {
        MainActor.assumeIsolated {
            for case let view as WKWebView in frame.subviews { Pages.shared.gone(view) }
        }
    }
}
