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

/// Built-in Voice God ("语音上帝") powered by server-proxied MiniMax TTS MP3 audio
/// with automatic local AVSpeechSynthesizer fallback when offline or unconfigured.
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
    private var audioPlayer: AVAudioPlayer?
    private var audioContinuation: CheckedContinuation<Bool, Never>?
    private var speechContinuation: CheckedContinuation<Void, Never>?
    private var playbackTask: Task<Void, Never>?

    private var remoteBaseURL: URL?
    private var remoteRoomCode: String = ""
    private var audioCache: [String: Data] = [:]
    private var audioCacheOrder: [String] = []
    private var inFlightTasks: [String: Task<Data?, Never>] = [:]
    private let maxCachedClips = 32

    private let urlSession: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 12
        cfg.timeoutIntervalForResource = 15
        return URLSession(configuration: cfg)
    }()

    private var lastSpokenCueId: Int = 0
    private var lastSpokenText: String = ""
    private var speechGeneration: Int = 0

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    func configure(baseURL: URL, roomCode: String) {
        let normalizedCode = roomCode.trimmingCharacters(in: .whitespacesAndNewlines)
        if remoteBaseURL != baseURL || remoteRoomCode != normalizedCode {
            remoteBaseURL = baseURL
            remoteRoomCode = normalizedCode
            audioCache.removeAll()
            audioCacheOrder.removeAll()
            for task in inFlightTasks.values {
                task.cancel()
            }
            inFlightTasks.removeAll()
        }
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

    func replay(_ lines: [String], cueId: Int? = nil) {
        guard !lines.isEmpty else { return }
        isMuted = false
        speakSequence(lines, cueId: cueId ?? activeCueId)
    }

    func stopSpeaking() {
        speechGeneration += 1
        playbackTask?.cancel()
        playbackTask = nil

        audioPlayer?.stop()
        audioPlayer = nil
        resumeAudioContinuation(false)

        synthesizer.stopSpeaking(at: .immediate)
        resumeSpeechContinuation()

        isSpeaking = false
        currentLine = ""
        deactivateAudioSession()
    }

    private func speakSequence(_ lines: [String], cueId: Int) {
        stopSpeaking()
        let gen = speechGeneration
        activeCueId = cueId

        guard !lines.isEmpty, !isMuted else { return }

        configureAudioSession()
        isSpeaking = true
        currentLine = lines.first ?? ""

        playbackTask = Task { [weak self] in
            guard let self else { return }
            for (idx, line) in lines.enumerated() {
                guard !Task.isCancelled, self.speechGeneration == gen, !self.isMuted else { return }

                self.isSpeaking = true
                self.currentLine = line

                // Preload next line in parallel while speaking current line.
                if idx + 1 < lines.count, cueId > 0 {
                    self.preloadAudio(cueId: cueId, lineIndex: idx + 1)
                }

                var playedRemotely = false
                if cueId > 0, let data = await self.fetchRemoteAudio(cueId: cueId, lineIndex: idx) {
                    guard !Task.isCancelled, self.speechGeneration == gen, !self.isMuted else { return }
                    playedRemotely = await self.playAudioData(data, generation: gen)
                }

                if !playedRemotely {
                    guard !Task.isCancelled, self.speechGeneration == gen, !self.isMuted else { return }
                    await self.speakLineLocally(line, generation: gen)
                }

                guard !Task.isCancelled, self.speechGeneration == gen, !self.isMuted else { return }
                if idx + 1 < lines.count {
                    let pauseNs: UInt64 = playedRemotely ? 550_000_000 : 1_200_000_000
                    try? await Task.sleep(nanoseconds: pauseNs)
                }
            }

            guard !Task.isCancelled, self.speechGeneration == gen else { return }
            self.isSpeaking = false
            self.currentLine = ""
            self.deactivateAudioSession()
        }
    }

    // MARK: - Remote MiniMax TTS Audio

    private func ttsURL(cueId: Int, lineIndex: Int) -> URL? {
        guard let baseURL = remoteBaseURL, !remoteRoomCode.isEmpty, cueId > 0, lineIndex >= 0 else {
            return nil
        }
        let roomPath = "/api/v1/rooms/\(remoteRoomCode)/tts"
        guard var components = URLComponents(url: baseURL.appendingPathComponent(roomPath), resolvingAgainstBaseURL: false) else {
            return nil
        }
        components.queryItems = [
            URLQueryItem(name: "cue", value: String(cueId)),
            URLQueryItem(name: "line", value: String(lineIndex))
        ]
        return components.url
    }

    private func cacheKey(cueId: Int, lineIndex: Int) -> String {
        "\(remoteRoomCode):\(cueId):\(lineIndex)"
    }

    private func preloadAudio(cueId: Int, lineIndex: Int) {
        let key = cacheKey(cueId: cueId, lineIndex: lineIndex)
        if audioCache[key] != nil || inFlightTasks[key] != nil {
            return
        }
        _ = startFetchTask(key: key, cueId: cueId, lineIndex: lineIndex)
    }

    private func fetchRemoteAudio(cueId: Int, lineIndex: Int) async -> Data? {
        let key = cacheKey(cueId: cueId, lineIndex: lineIndex)
        if let cached = audioCache[key] {
            return cached
        }
        let task = inFlightTasks[key] ?? startFetchTask(key: key, cueId: cueId, lineIndex: lineIndex)
        return await task.value
    }

    private func startFetchTask(key: String, cueId: Int, lineIndex: Int) -> Task<Data?, Never> {
        let url = ttsURL(cueId: cueId, lineIndex: lineIndex)
        let session = urlSession
        let task = Task<Data?, Never> { [weak self] in
            defer {
                Task { @MainActor [weak self] in
                    self?.inFlightTasks.removeValue(forKey: key)
                }
            }
            guard let url else { return nil }
            var request = URLRequest(url: url)
            request.httpMethod = "GET"
            request.cachePolicy = .returnCacheDataElseLoad
            do {
                let (data, response) = try await session.data(for: request)
                guard let http = response as? HTTPURLResponse,
                      http.statusCode == 200,
                      !data.isEmpty else {
                    return nil
                }
                await MainActor.run { [weak self] in
                    self?.storeCache(key: key, data: data)
                }
                return data
            } catch {
                return nil
            }
        }
        inFlightTasks[key] = task
        return task
    }

    private func storeCache(key: String, data: Data) {
        if audioCache[key] == nil {
            audioCacheOrder.append(key)
        }
        audioCache[key] = data
        while audioCacheOrder.count > maxCachedClips {
            let oldest = audioCacheOrder.removeFirst()
            audioCache.removeValue(forKey: oldest)
        }
    }

    private func playAudioData(_ data: Data, generation: Int) async -> Bool {
        guard speechGeneration == generation, !isMuted else { return false }
        do {
            let player = try AVAudioPlayer(data: data)
            player.delegate = self
            player.volume = 1.0
            guard player.prepareToPlay(), player.play() else {
                return false
            }
            audioPlayer = player
            return await withCheckedContinuation { continuation in
                self.resumeAudioContinuation(false)
                self.audioContinuation = continuation
            }
        } catch {
            return false
        }
    }

    private func resumeAudioContinuation(_ finished: Bool) {
        if let cont = audioContinuation {
            audioContinuation = nil
            cont.resume(returning: finished)
        }
    }

    // MARK: - Local AVSpeechSynthesizer Fallback

    private func speakLineLocally(_ line: String, generation: Int) async {
        guard speechGeneration == generation, !isMuted else { return }
        synthesizer.stopSpeaking(at: .immediate)
        try? await Task.sleep(nanoseconds: 50_000_000)
        guard speechGeneration == generation, !isMuted else { return }

        let utterance = TrackedSpeechUtterance(string: line, generation: generation)
        utterance.voice = preferredChineseVoice()
        utterance.rate = 0.47
        utterance.pitchMultiplier = 0.96
        utterance.volume = 1.0

        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            self.resumeSpeechContinuation()
            self.speechContinuation = continuation
            self.synthesizer.speak(utterance)
        }
    }

    private func resumeSpeechContinuation() {
        if let cont = speechContinuation {
            speechContinuation = nil
            cont.resume()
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

extension AvalonVoiceGod: AVAudioPlayerDelegate {
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            if self.audioPlayer === player {
                self.audioPlayer = nil
            }
            self.resumeAudioContinuation(flag)
        }
    }

    nonisolated func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        Task { @MainActor in
            if self.audioPlayer === player {
                self.audioPlayer = nil
            }
            self.resumeAudioContinuation(false)
        }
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
            self.resumeSpeechContinuation()
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        let gen = (utterance as? TrackedSpeechUtterance)?.generation
        Task { @MainActor in
            if let gen, gen != self.speechGeneration { return }
            self.resumeSpeechContinuation()
        }
    }
}
