import Foundation
import AVFoundation
import Combine

private final class TrackedSpeechUtterance: AVSpeechUtterance {
    let generation: Int

    init(string: String, generation: Int) {
        self.generation = generation
        super.init(string: string)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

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
    @Published private(set) var activeCueId: Int = 0

    private let synthesizer = AVSpeechSynthesizer()
    private var lastSpokenCueId: Int = 0
    private var lastSpokenText: String = ""
    private var speechGeneration: Int = 0

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    func handleCue(_ cue: AvalonVoiceCue) {
        guard cue.id != lastSpokenCueId || cue.text != lastSpokenText else { return }
        lastSpokenCueId = cue.id
        lastSpokenText = cue.text
        activeCueId = cue.id

        guard !isMuted else {
            stopSpeaking()
            return
        }

        if let seq = cue.sequence, !seq.isEmpty {
            speakSequence(seq, cueId: cue.id)
        } else if !cue.text.isEmpty {
            speakSequence([cue.text], cueId: cue.id)
        } else {
            stopSpeaking()
        }
    }

    func replay(_ lines: [String]) {
        guard !lines.isEmpty else { return }
        isMuted = false
        speakSequence(lines, cueId: activeCueId)
    }

    func stopSpeaking() {
        speechGeneration += 1
        synthesizer.stopSpeaking(at: .immediate)
        isSpeaking = false
        currentLine = ""
        deactivateAudioSession()
    }

    private func speakSequence(_ lines: [String], cueId: Int) {
        speechGeneration += 1
        let gen = speechGeneration
        activeCueId = cueId

        configureAudioSession()
        synthesizer.stopSpeaking(at: .immediate)

        // Immediately show the first line of the new cue so stale lines from
        // the previous phase can never linger on screen.
        isSpeaking = true
        currentLine = lines.first ?? ""

        // Defer enqueueing slightly past stopSpeaking(.immediate) so AVSpeechSynthesizer
        // does not drop or race the new utterances against pending cancel callbacks.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) { [weak self] in
            guard let self, self.speechGeneration == gen, !self.isMuted else { return }
            let voice = self.preferredChineseVoice()
            for (idx, line) in lines.enumerated() {
                let utterance = TrackedSpeechUtterance(string: line, generation: gen)
                utterance.voice = voice
                utterance.rate = 0.47
                utterance.pitchMultiplier = 0.96
                utterance.volume = 1.0
                utterance.preUtteranceDelay = idx == 0 ? 0.1 : 0.6
                utterance.postUtteranceDelay = lines.count > 1 ? 1.8 : 0.3
                self.synthesizer.speak(utterance)
            }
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
        let gen = (utterance as? TrackedSpeechUtterance)?.generation
        Task { @MainActor in
            if let gen, gen != self.speechGeneration { return }
            self.isSpeaking = true
            self.currentLine = text
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let gen = (utterance as? TrackedSpeechUtterance)?.generation
        Task { @MainActor in
            if let gen, gen != self.speechGeneration { return }
            if !synthesizer.isSpeaking {
                self.isSpeaking = false
                self.currentLine = ""
                self.deactivateAudioSession()
            }
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        let gen = (utterance as? TrackedSpeechUtterance)?.generation
        Task { @MainActor in
            if let gen, gen != self.speechGeneration { return }
            if !synthesizer.isSpeaking {
                self.isSpeaking = false
                self.currentLine = ""
                self.deactivateAudioSession()
            }
        }
    }
}
