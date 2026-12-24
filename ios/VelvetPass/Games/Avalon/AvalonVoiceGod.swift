import Foundation
import AVFoundation
import Combine

/// Built-in Voice God ("语音上帝") powered by AVSpeechSynthesizer.
/// Speaks every server-driven Avalon phase transition & night narration sequence
/// with a calm, authoritative tabletop narrator cadence. Enabled by default on
/// all phones with a 1-tap mute toggle.
@MainActor
final class AvalonVoiceGod: NSObject, ObservableObject {
    @Published var isMuted: Bool = false {
        didSet {
            if isMuted {
                stopSpeaking()
            }
        }
    }
    @Published private(set) var isSpeaking: Bool = false
    @Published private(set) var currentLine: String = ""

    private let synthesizer = AVSpeechSynthesizer()
    private var lastSpokenCueId: Int = 0
    private var speechGeneration: Int = 0

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    func handleCue(_ cue: AvalonVoiceCue) {
        guard cue.id != lastSpokenCueId else { return }
        lastSpokenCueId = cue.id
        guard !isMuted else { return }

        if let seq = cue.sequence, !seq.isEmpty {
            speakSequence(seq)
        } else if !cue.text.isEmpty {
            speakSequence([cue.text])
        }
    }

    func replay(_ lines: [String]) {
        guard !lines.isEmpty else { return }
        isMuted = false
        speakSequence(lines)
    }

    func stopSpeaking() {
        speechGeneration += 1
        synthesizer.stopSpeaking(at: .immediate)
        isSpeaking = false
        currentLine = ""
        deactivateAudioSession()
    }

    private func speakSequence(_ lines: [String]) {
        speechGeneration += 1
        configureAudioSession()
        synthesizer.stopSpeaking(at: .immediate)

        let voice = preferredChineseVoice()
        for (idx, line) in lines.enumerated() {
            let utterance = AVSpeechUtterance(string: line)
            utterance.voice = voice
            utterance.rate = 0.47
            utterance.pitchMultiplier = 0.96
            utterance.volume = 1.0
            utterance.preUtteranceDelay = idx == 0 ? 0.2 : 0.8
            utterance.postUtteranceDelay = lines.count > 1 ? 2.4 : 0.3
            synthesizer.speak(utterance)
        }
    }

    private func preferredChineseVoice() -> AVSpeechSynthesisVoice? {
        let voices = AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix("zh-CN") }
        if let premium = voices.first(where: { $0.quality == .enhanced }) {
            return premium
        }
        return AVSpeechSynthesisVoice(language: "zh-CN")
    }

    private func configureAudioSession() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? session.setActive(true)
    }

    private func deactivateAudioSession() {
        let session = AVAudioSession.sharedInstance()
        try? session.setActive(false, options: .notifyOthersOnDeactivation)
    }
}

extension AvalonVoiceGod: AVSpeechSynthesizerDelegate {
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance) {
        let text = utterance.speechString
        Task { @MainActor in
            self.isSpeaking = true
            self.currentLine = text
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in
            if !synthesizer.isSpeaking {
                self.isSpeaking = false
                self.currentLine = ""
                self.deactivateAudioSession()
            }
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in
            if !synthesizer.isSpeaking {
                self.isSpeaking = false
                self.currentLine = ""
                self.deactivateAudioSession()
            }
        }
    }
}
