import CoreImage.CIFilterBuiltins
import Observation
import SwiftUI
import UIKit

/// What the app's own screens need to know, as `rules.js.txt` describes it for "host".
struct DraftView: Decodable, Equatable {
    struct Player: Decodable, Equatable, Identifiable {
        var id: String
        var name: String
        var color: Int
        var paint: [String]
        var on: Bool
        var host: Bool?
    }

    var phase = "lobby"
    var paused = false
    var topic = ""
    var rounds = 4
    var clock = 45
    var grades = true
    var players: [Player] = []
    // Newer settings are optional, so a page from an older version can't stop the whole view from reading.
    var trades: Bool?
    var prep: Int?
    var positions: Bool?
    var slots: [String]?
    var suggested: [String]?
    var poll: Poll?

    /// The room's vote on a topic.
    struct Poll: Decodable, Equatable {
        var id: Int
        var options: [String]
        var counts: [Int]
        var winner: Int?
        var mine: Int?
    }

    var inRoom: Bool { phase == "lobby" }
    var isOver: Bool { phase == "champ" }
}

/// Runs the whole show: the draft, the page friends join on, the TV and the sound.
@MainActor
@Observable
final class Show {
    static let shared = Show()

    private(set) var draft = DraftView()
    /// Like 192.168.1.20:8080. Nil when there's no Wi-Fi.
    private(set) var address: String?
    private(set) var qrCode: UIImage?
    private(set) var topics: [String] = []

    @ObservationIgnored private var host: GameHost?
    @ObservationIgnored private let booth = Booth()
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var lastTV = false
    @ObservationIgnored private var ticks = 0
    /// This phone's own seat, kept between launches.
    @ObservationIgnored private let seat: String = {
        if let seat = UserDefaults.standard.string(forKey: "seat") { return seat }
        let seat = UUID().uuidString
        UserDefaults.standard.set(seat, forKey: "seat")
        return seat
    }()

    var me: DraftView.Player? { draft.players.first { $0.host == true } }

    private init() {
        guard let host = GameHost(file: { Bundle.main.url(forResource: $0, withExtension: nil) }) else {
            assertionFailure("The game's files are missing")
            return
        }
        self.host = host
        topics = host.rules.topics
        host.changed = { [weak self] in MainActor.assumeIsolated { self?.refresh() } }
        host.happened = { [weak self] events in MainActor.assumeIsolated { self?.booth.play(events) } }
        #if DEBUG
        TestDoors.open(on: host)
        #endif
        Pages.shared.phoneKey = seat
        Pages.shared.act = { [weak self] message in self?.act(message) ?? Data() }
        Pages.shared.current = { [weak self] page in self?.view(for: page) ?? "{}" }
    }

    // MARK: Opening and closing

    /// Opens the room. Safe to call again whenever the app comes back to the front.
    func open() {
        guard let host else { return }
        if timer == nil {
            if let saved = try? String(contentsOf: Self.saveFile, encoding: .utf8) { host.rules.restore(saved) }
            run(["t": "hostKey", "key": seat])
            host.rules.connected(seat, true)
            TVDisplay.shared.show { WebScreen(page: .tv).ignoresSafeArea() }
            // Both take a moment the first time, so get them going before the draft needs them.
            booth.warmUp()
            Pages.shared.warmUp()
            let timer = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.tick() } }
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
        }
        host.server.start()
        UIApplication.shared.isIdleTimerDisabled = true
        findAddress()
        refresh()
    }

    func close() { save() }

    private func tick() {
        host?.tick()
        ticks += 1
        if ticks % 20 == 0 { findAddress() }
        if TVDisplay.shared.isConnected != lastTV {
            lastTV.toggle()
            run(["t": "tv", "on": lastTV])
        }
    }

    private func refresh() {
        guard let host, let view = try? JSONDecoder().decode(DraftView.self, from: Data(host.rules.view("host").utf8)) else { return }
        if view != draft { draft = view }
        Pages.shared.push()
        save()
    }

    private func view(for page: Pages.Page) -> String { host?.rules.view(page == .tv ? "tv" : seat) ?? "{}" }

    private static let saveFile = URL.applicationSupportDirectory.appending(path: "draft.json")

    /// If iOS closes the app mid-draft, it opens again where it was, paused.
    private func save() {
        guard let text = host?.rules.save() else { return }
        let file = Self.saveFile
        DispatchQueue.global(qos: .utility).async {
            try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? text.write(to: file, atomically: true, encoding: .utf8)
        }
    }

    private func findAddress() {
        let found = WebServer.localAddress().map { "\($0):\(host?.server.port ?? 8080)" }
        guard found != address || (found != nil && qrCode == nil) else { return }
        address = found
        qrCode = found.flatMap { Self.qrCode("http://\($0)/") }
        Pages.shared.setRoom(qrCode: qrCode?.pngData(), address: found)
    }

    private static func qrCode(_ text: String) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let code = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 12, y: 12)),
              let image = CIContext().createCGImage(code, from: code.extent) else { return nil }
        return UIImage(cgImage: image)
    }

    // MARK: What this phone can do

    /// As the host: set up, start, pause and so on. Returns what went wrong, if anything.
    @discardableResult
    func run(_ message: [String: Any]) -> String? { Self.problem(host?.handle("host", message)) }

    /// As one of the players.
    @discardableResult
    func act(_ message: [String: Any]) -> Data { host?.handle(seat, message) ?? Data() }

    /// Takes a seat in the draft, or changes the name on it.
    func join(as name: String) -> String? { Self.problem(act(["t": "join", "name": name])) }

    func leave() {
        if let me { run(["t": "remove", "id": me.id]) }
    }

    func setColor(_ color: Int) { act(["t": "color", "c": color]) }

    private static func problem(_ answer: Data?) -> String? {
        guard let answer, let result = (try? JSONSerialization.jsonObject(with: answer)) as? [String: Any],
              result["ok"] as? Bool == false else { return nil }
        return result["why"] as? String ?? ""
    }
}
