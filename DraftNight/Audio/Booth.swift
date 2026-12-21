import AVFoundation

/// Every sound in the show. They all play from this phone, never from the TV's page, because a web
/// page nobody has touched stays silent on a real iPhone. Screen Mirroring carries them to the TV.
///
/// It all runs on a queue of its own: waking up audio and looking through the voices can each take
/// seconds, and the draft has to keep moving.
final class Booth: @unchecked Sendable {
    private let queue = DispatchQueue(label: "booth", qos: .userInitiated)
    private var players: [String: AVAudioPlayer] = [:]
    private var announcer: AVSpeechSynthesizer?
    private var voice: AVSpeechSynthesisVoice?
    private var ready = false
    /// Goes up when the show moves on, so anything still waiting from before gets dropped.
    private var cue = 0

    private static let names = ["open", "onclock", "pickin", "reveal", "round", "vote", "champ", "join", "tick", "buzzer", "snap", "grade", "aplus", "roll", "count", "trade", "snipe"]

    /// Gets everything ready before the first sound is needed.
    func warmUp() { queue.async { self.prepare() } }

    func play(_ events: [[String: Any]]) {
        for event in events {
            if event["cut"] != nil {
                queue.async { self.cue += 1 }
                continue
            }
            let wait = (event["after"] as? Double ?? 0) / 1000
            let sound = event["sound"] as? String
            let line = event["say"] as? String
            let time = DispatchTime.now() + wait
            queue.async {
                let cue = self.cue
                self.queue.asyncAfter(deadline: time) {
                    guard cue == self.cue else { return }
                    if let sound { self.play(sound) }
                    if let line { self.say(line) }
                }
            }
        }
    }

    // MARK: On the queue

    private func prepare() {
        guard !ready else { return }
        ready = true
        // Plays with the phone on silent, and over anyone's music rather than stopping it.
        try? AVAudioSession.sharedInstance().setCategory(.playback, options: .mixWithOthers)
        for name in Self.names {
            guard let file = Bundle.main.url(forResource: name, withExtension: "m4a") else { continue }
            players[name] = try? AVAudioPlayer(contentsOf: file)
            players[name]?.prepareToPlay()
        }
        voice = Self.bestVoice()
        announcer = AVSpeechSynthesizer()
    }

    private func play(_ name: String) {
        guard AppSettings.sounds else { return }
        prepare()
        if name != "roll", name != "count" { players["roll"]?.setVolume(0, fadeDuration: 0.12) }
        players[name]?.volume = 1
        players[name]?.currentTime = 0
        players[name]?.play()
    }

    private func say(_ line: String) {
        guard AppSettings.announcer else { return }
        prepare()
        if announcer?.isSpeaking == true { announcer?.stopSpeaking(at: .immediate) }
        let words = AVSpeechUtterance(string: line)
        words.voice = voice
        words.rate = AVSpeechUtteranceDefaultSpeechRate * 0.96
        words.pitchMultiplier = 0.94
        announcer?.speak(words)
    }

    /// The best English voice on this phone. Better ones can be downloaded in Settings, under
    /// Accessibility, and get picked up by themselves.
    private static func bestVoice() -> AVSpeechSynthesisVoice? {
        let better = AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language.hasPrefix("en") && $0.quality != .default && !$0.voiceTraits.contains(.isNoveltyVoice) }
            .max { a, b in
                (a.quality.rawValue, a.language == "en-US" ? 1 : 0) < (b.quality.rawValue, b.language == "en-US" ? 1 : 0)
            }
        return better ?? AVSpeechSynthesisVoice(language: "en-US")
    }
}
