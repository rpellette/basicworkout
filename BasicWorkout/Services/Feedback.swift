import AVFAudio
import Foundation
import UIKit

enum Cue: String, CaseIterable, Sendable {
    case start
    case tick
    case warn
    case go
    case final
    case finalTick
    case rest
    case done
}

@MainActor
final class Feedback {
    static let shared = Feedback()

    private var players: [Cue: AVAudioPlayer] = [:]
    private let synth = AVSpeechSynthesizer()
    private var pendingSpeech: DispatchWorkItem?

    private init() {
        configureAudioSession()
        preloadPlayers()
    }

    private func configureAudioSession() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default, options: [.mixWithOthers, .duckOthers])
    }

    private func preloadPlayers() {
        for cue in Cue.allCases {
            guard let url = Bundle.main.url(forResource: cue.rawValue, withExtension: "wav"),
                  let player = try? AVAudioPlayer(contentsOf: url) else {
                continue
            }
            player.prepareToPlay()
            players[cue] = player
        }
    }

    func play(_ cue: Cue, settings: Settings) {
        if settings.sound {
            playSound(cue)
        }
        if settings.haptics {
            triggerHaptic(for: cue)
        }
    }

    func playSound(_ cue: Cue) {
        let session = AVAudioSession.sharedInstance()
        try? session.setActive(true, options: [])
        if let player = players[cue] {
            player.currentTime = 0
            player.play()
        }
    }

    func triggerHaptic(for cue: Cue) {
        switch cue {
        case .tick, .finalTick:
            let gen = UIImpactFeedbackGenerator(style: .light)
            gen.impactOccurred()
        case .warn:
            let gen = UIImpactFeedbackGenerator(style: .medium)
            gen.impactOccurred()
        case .start, .go, .final, .rest:
            let gen = UIImpactFeedbackGenerator(style: .heavy)
            gen.impactOccurred()
        case .done:
            let gen = UINotificationFeedbackGenerator()
            gen.notificationOccurred(.success)
        }
    }

    func selectionHaptic(settings: Settings) {
        guard settings.haptics else { return }
        let gen = UISelectionFeedbackGenerator()
        gen.selectionChanged()
    }

    func speak(_ text: String, settings: Settings, delay: TimeInterval = 0) {
        guard settings.voice, !text.isEmpty else { return }
        speakRaw(text, voiceId: settings.voiceId, delay: delay)
    }

    func previewVoice(voiceId: String?) {
        speakRaw("Leg day. Get ready. Goblet squat.", voiceId: voiceId, delay: 0)
    }

    func stopSpeech() {
        pendingSpeech?.cancel()
        pendingSpeech = nil
        if synth.isSpeaking {
            synth.stopSpeaking(at: .immediate)
        }
    }

    private func speakRaw(_ text: String, voiceId: String?, delay: TimeInterval) {
        pendingSpeech?.cancel()
        pendingSpeech = nil

        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            let session = AVAudioSession.sharedInstance()
            try? session.setActive(true, options: [])
            if self.synth.isSpeaking {
                self.synth.stopSpeaking(at: .immediate)
            }
            let utterance = AVSpeechUtterance(string: text)
            utterance.voice = Self.resolveVoice(id: voiceId)
            utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 1.02
            utterance.pitchMultiplier = 1.0
            self.synth.speak(utterance)
        }

        if delay > 0 {
            pendingSpeech = work
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
        } else {
            work.perform()
        }
    }

    static func availableEnglishVoices() -> [AVSpeechSynthesisVoice] {
        AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language.lowercased().hasPrefix("en") }
            .filter { !$0.voiceTraits.contains(.isNoveltyVoice) }
            .sorted { a, b in
                if a.quality != b.quality {
                    return a.quality.rawValue > b.quality.rawValue
                }
                return a.name < b.name
            }
    }

    static func resolveVoice(id: String?) -> AVSpeechSynthesisVoice? {
        if let id, let v = AVSpeechSynthesisVoice(identifier: id) {
            return v
        }
        let voices = availableEnglishVoices()
        let usVoices = voices.filter { $0.language == "en-US" }
        if let enhanced = usVoices.first(where: { $0.quality == .enhanced || $0.quality == .premium }) {
            return enhanced
        }
        if let samantha = usVoices.first(where: { $0.name == "Samantha" }) {
            return samantha
        }
        return usVoices.first ?? voices.first ?? AVSpeechSynthesisVoice(language: "en-US")
    }
}
