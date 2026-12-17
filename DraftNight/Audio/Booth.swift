import AVFoundation

/// Every sound in the show. They all play from this phone, never from the TV's page, because a web
/// page nobody has touched stays silent on a real iPhone. Screen Mirroring carries them to the TV.
@MainActor
final class Booth {
    private var players: [String: AVAudioPlayer] = [:]
    private let announcer = AVSpeechSynthesizer()
    private lazy var voice = Self.bestVoice()
    private var ready = false

    func play(_ events: [[String: Any]]) {
        for event in events {
            let wait = (event["after"] as? Double ?? 0) / 1000
            if let sound = event["sound"] as? String {
                after(wait) { $0.play(sound) }
            } else if let line = event["say"] as? String {
                after(wait) { $0.say(line) }
            }
        }
    }

    private func after(_ seconds: Double, _ action: @escaping @MainActor (Booth) -> Void) {
        guard seconds > 0 else { return action(self) }
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            MainActor.assumeIsolated { if let self { action(self) } }
        }
    }

    private func prepare() {
        guard !ready else { return }
        ready = true
        // Plays with the phone on silent, and over anyone's music rather than stopping it.
        try? AVAudioSession.sharedInstance().setCategory(.playback, options: .mixWithOthers)
        try? AVAudioSession.sharedInstance().setActive(true)
    }

    private func play(_ name: String) {
        guard AppSettings.sounds else { return }
        prepare()
        if players[name] == nil, let file = Bundle.main.url(forResource: name, withExtension: "m4a") {
            players[name] = try? AVAudioPlayer(contentsOf: file)
            players[name]?.prepareToPlay()
        }
        players[name]?.currentTime = 0
        players[name]?.play()
    }

    private func say(_ line: String) {
        guard AppSettings.announcer else { return }
        prepare()
        if announcer.isSpeaking { announcer.stopSpeaking(at: .immediate) }
        let words = AVSpeechUtterance(string: line)
        words.voice = voice
        words.rate = AVSpeechUtteranceDefaultSpeechRate * 0.96
        words.pitchMultiplier = 0.94
        announcer.speak(words)
    }

    /// The best English voice on this phone. Better ones can be downloaded in Settings, under
    /// Accessibility, and get picked up by themselves.
    private static func bestVoice() -> AVSpeechSynthesisVoice? {
        let usual = AVSpeechSynthesisVoice(language: "en-US")
        let better = AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language.hasPrefix("en") && $0.quality != .default && !$0.voiceTraits.contains(.isNoveltyVoice) }
            .max { a, b in
                (a.quality.rawValue, a.language == "en-US" ? 1 : 0) < (b.quality.rawValue, b.language == "en-US" ? 1 : 0)
            }
        return better ?? usual
    }
}
