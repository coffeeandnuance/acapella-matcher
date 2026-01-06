import Foundation
import AVFoundation

@MainActor
final class MixPlaybackController: ObservableObject {
    @Published private(set) var statusMessage: String = "Pick a match and hit Preview to hear the blend."
    @Published private(set) var isLoading: Bool = false
    @Published private(set) var isPlaying: Bool = false
    @Published private(set) var adjustmentSummary: String = ""
    @Published private(set) var activeMatchID: TrackMatch.ID?
    @Published private(set) var acapellaProgress: Double = 0
    @Published private(set) var instrumentalProgress: Double = 0
    @Published private(set) var acapellaDuration: TimeInterval = 0
    @Published private(set) var instrumentalDuration: TimeInterval = 0
    @Published var acapellaGain: Float = 1.0 {
        didSet { updateVolumes() }
    }
    @Published var instrumentalGain: Float = 1.0 {
        didSet { updateVolumes() }
    }
    @Published var isVocalMuted: Bool = false {
        didSet { updateVolumes() }
    }
    @Published var isInstrumentalMuted: Bool = false {
        didSet { updateVolumes() }
    }
    @Published var acapellaPitchPercent: Double = 0 {
        didSet { updatePitch() }
    }
    @Published var instrumentalPitchPercent: Double = 0 {
        didSet { updatePitch() }
    }
    @Published private(set) var isVocalTapMuted: Bool = false
    @Published private(set) var isInstrumentalTapMuted: Bool = false

    private var engine: AVAudioEngine?
    private var vocalNode: AVAudioPlayerNode?
    private var instrumentalNode: AVAudioPlayerNode?
    private var vocalTimePitch: AVAudioUnitTimePitch?
    private var instrumentalTimePitch: AVAudioUnitTimePitch?
    private var currentSession: MixSession?
    private var progressTimer: Timer?
    private var hasTriggeredCompletion = false
    private var acapellaBasePitchCents: Float = 0
    private var instrumentalBasePitchCents: Float = 0
    private var acapellaStartFrame: AVAudioFramePosition = 0
    private var instrumentalStartFrame: AVAudioFramePosition = 0

    func preview(acapella: Track, match: TrackMatch) {
        stop()
        guard FileManager.default.fileExists(atPath: acapella.url.path),
              FileManager.default.fileExists(atPath: match.instrumental.url.path) else {
            statusMessage = "Missing audio files on disk."
            return
        }

        statusMessage = "Loading mix…"
        isLoading = true

        Task.detached(priority: .userInitiated) { [weak self] in
            guard let self else { return }
            do {
                let context = try MixSession.build(acapella: acapella, match: match)
                try await MainActor.run {
                    try self.configureEngine(with: context)
                    self.currentSession = context
                    self.acapellaDuration = context.acapellaDuration
                    self.instrumentalDuration = context.instrumentalDuration
                    self.acapellaProgress = 0
                    self.instrumentalProgress = 0
                    try self.startPlayback(session: context)
                    self.adjustmentSummary = context.adjustments.description
                    self.activeMatchID = match.id
                    self.statusMessage = "Playing \(acapella.title) + \(match.instrumental.title)"
                    self.isPlaying = true
                    self.isLoading = false
                }
            } catch {
                await MainActor.run {
                    self.statusMessage = "Playback failed: \(error.localizedDescription)"
                    self.isLoading = false
                    self.isPlaying = false
                }
            }
        }
    }

    func stop() {
        progressTimer?.invalidate()
        progressTimer = nil
        let hadEngine = engine != nil
        if hadEngine {
            vocalNode?.stop()
            instrumentalNode?.stop()
            engine?.stop()
        }
        resetPlaybackState(clearSession: hadEngine)
    }

    private func resetPlaybackState(clearSession: Bool) {
        engine = nil
        vocalNode = nil
        instrumentalNode = nil
        vocalTimePitch = nil
        instrumentalTimePitch = nil
        if clearSession {
            currentSession = nil
            acapellaDuration = 0
            instrumentalDuration = 0
        }
        acapellaStartFrame = 0
        instrumentalStartFrame = 0
        acapellaProgress = 0
        instrumentalProgress = 0
        isPlaying = false
        isLoading = false
        activeMatchID = nil
        isVocalTapMuted = false
        isInstrumentalTapMuted = false
        hasTriggeredCompletion = false
        statusMessage = "Stopped."
    }

    private func configureEngine(with session: MixSession) throws {
        let engine = AVAudioEngine()
        let vocalNode = AVAudioPlayerNode()
        let instrumentalNode = AVAudioPlayerNode()
        let vocalTimePitch = AVAudioUnitTimePitch()
        let instrumentalTimePitch = AVAudioUnitTimePitch()

        vocalTimePitch.rate = session.adjustments.tempoRate
        vocalTimePitch.pitch = session.adjustments.pitchShiftCents
        instrumentalTimePitch.rate = 1.0
        acapellaBasePitchCents = session.adjustments.pitchShiftCents
        instrumentalBasePitchCents = 0

        engine.attach(vocalNode)
        engine.attach(instrumentalNode)
        engine.attach(vocalTimePitch)
        engine.attach(instrumentalTimePitch)

        engine.connect(vocalNode, to: vocalTimePitch, format: session.acapellaFile.processingFormat)
        engine.connect(vocalTimePitch, to: engine.mainMixerNode, format: session.acapellaFile.processingFormat)

        engine.connect(instrumentalNode, to: instrumentalTimePitch, format: session.instrumentalFile.processingFormat)
        engine.connect(instrumentalTimePitch, to: engine.mainMixerNode, format: session.instrumentalFile.processingFormat)

        self.engine = engine
        self.vocalNode = vocalNode
        self.instrumentalNode = instrumentalNode
        self.vocalTimePitch = vocalTimePitch
        self.instrumentalTimePitch = instrumentalTimePitch
        updatePitch()
    }

    private func startPlayback(session: MixSession) throws {
        guard let engine else {
            throw NSError(domain: "MixPlaybackController", code: -1, userInfo: [NSLocalizedDescriptionKey: "Engine not configured"])
        }

        scheduleTrack(.acapella, startProgress: acapellaProgress, withCompletion: true, resumePlayback: false)
        scheduleTrack(.instrumental, startProgress: instrumentalProgress, withCompletion: false, resumePlayback: false)

        try engine.start()
        vocalNode?.play()
        instrumentalNode?.play()
        startProgressTimer()
        updateVolumes()
        updatePitch()
    }

    func scrub(track: TrackType, to progress: Double) {
        guard currentSession != nil, engine != nil else { return }
        let clamped = max(0, min(1, progress))
        scheduleTrack(track, startProgress: clamped, withCompletion: track == .acapella, resumePlayback: isPlaying)
    }

    func setTapMute(for track: TrackType, active: Bool) {
        switch track {
        case .acapella:
            isVocalTapMuted = active
        case .instrumental:
            isInstrumentalTapMuted = active
        }
        updateVolumes()
    }

    private func scheduleTrack(_ track: TrackType, startProgress: Double, withCompletion: Bool, resumePlayback: Bool) {
        guard let session = currentSession else { return }
        let file: AVAudioFile
        let totalFrames: AVAudioFramePosition
        let node: AVAudioPlayerNode?

        switch track {
        case .acapella:
            file = session.acapellaFile
            totalFrames = session.acapellaLength
            node = vocalNode
        case .instrumental:
            file = session.instrumentalFile
            totalFrames = session.instrumentalLength
            node = instrumentalNode
        }

        guard let playerNode = node, totalFrames > 0 else { return }

        let clampedProgress = max(0, min(1, startProgress))
        var startFrame = AVAudioFramePosition(Double(totalFrames) * clampedProgress)
        startFrame = max(0, min(totalFrames - 1, startFrame))
        var remaining = totalFrames - startFrame

        playerNode.stop()
        if remaining <= 0 {
            if track == .acapella {
                handleMixFinished()
            }
            return
        }

        remaining = min(remaining, AVAudioFramePosition(UInt32.max))
        let frameCount = AVAudioFrameCount(remaining)

        playerNode.scheduleSegment(
            file,
            startingFrame: startFrame,
            frameCount: frameCount,
            at: nil,
            completionHandler: nil
        )

        if resumePlayback {
            playerNode.play()
        }

        if track == .acapella {
            acapellaStartFrame = startFrame
            acapellaProgress = clampedProgress
            hasTriggeredCompletion = false
        } else {
            instrumentalStartFrame = startFrame
            instrumentalProgress = clampedProgress
        }
    }

    private func handleMixFinished() {
        stop()
        statusMessage = "Mix finished."
    }

    private func startProgressTimer() {
        progressTimer?.invalidate()
        guard currentSession != nil else { return }
        let timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.updateProgress()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        progressTimer = timer
    }

    private func updateProgress() {
        guard let session = currentSession else { return }
        if let nodeTime = vocalNode?.lastRenderTime,
           let playerTime = vocalNode?.playerTime(forNodeTime: nodeTime) {
            let total = max(1, session.acapellaLength)
            let playedFrames = AVAudioFramePosition(playerTime.sampleTime)
            let absolute = min(total, acapellaStartFrame + playedFrames)
            acapellaProgress = min(1, max(0, Double(absolute) / Double(total)))
        }

        if let nodeTime = instrumentalNode?.lastRenderTime,
           let playerTime = instrumentalNode?.playerTime(forNodeTime: nodeTime) {
            let total = max(1, session.instrumentalLength)
            let playedFrames = AVAudioFramePosition(playerTime.sampleTime)
            let absolute = min(total, instrumentalStartFrame + playedFrames)
            instrumentalProgress = min(1, max(0, Double(absolute) / Double(total)))
        }

        if isPlaying && !hasTriggeredCompletion && acapellaProgress >= 0.999 {
            hasTriggeredCompletion = true
            handleMixFinished()
        }
    }

    private func updateVolumes() {
        guard let vocalNode, let instrumentalNode else { return }
        let vocalMuted = isVocalMuted || isVocalTapMuted
        let instMuted = isInstrumentalMuted || isInstrumentalTapMuted
        vocalNode.volume = vocalMuted ? 0.0 : max(0, acapellaGain)
        instrumentalNode.volume = instMuted ? 0.0 : max(0, instrumentalGain)
    }

    private func updatePitch() {
        guard let vocalTimePitch, let instrumentalTimePitch else { return }
        vocalTimePitch.pitch = acapellaBasePitchCents + Float(acapellaPitchPercent * 100.0)
        instrumentalTimePitch.pitch = instrumentalBasePitchCents + Float(instrumentalPitchPercent * 100.0)
    }
}

private struct MixSession {
    let acapellaFile: AVAudioFile
    let instrumentalFile: AVAudioFile
    let adjustments: MixAdjustments
    let acapellaLength: AVAudioFramePosition
    let instrumentalLength: AVAudioFramePosition
    let acapellaSampleRate: Double
    let instrumentalSampleRate: Double

    var acapellaDuration: TimeInterval {
        guard acapellaSampleRate > 0 else { return 0 }
        return Double(acapellaLength) / acapellaSampleRate
    }

    var instrumentalDuration: TimeInterval {
        guard instrumentalSampleRate > 0 else { return 0 }
        return Double(instrumentalLength) / instrumentalSampleRate
    }
}

private extension MixSession {
    static func build(acapella: Track, match: TrackMatch) throws -> MixSession {
        let acapellaFile = try AVAudioFile(forReading: acapella.url)
        let instrumentalFile = try AVAudioFile(forReading: match.instrumental.url)
        let adjustments = MixAdjustments(acapella: acapella, match: match)
        return MixSession(
            acapellaFile: acapellaFile,
            instrumentalFile: instrumentalFile,
            adjustments: adjustments,
            acapellaLength: acapellaFile.length,
            instrumentalLength: instrumentalFile.length,
            acapellaSampleRate: acapellaFile.processingFormat.sampleRate,
            instrumentalSampleRate: instrumentalFile.processingFormat.sampleRate
        )
    }
}

private struct MixAdjustments {
    let tempoRate: Float
    let pitchShiftSemitones: Double
    let targetBPM: Double
    let referenceBPM: Double

    var pitchShiftCents: Float {
        Float(pitchShiftSemitones * 100.0)
    }

    var description: String {
        var lines: [String] = []
        lines.append("Tempo rate: \(String(format: "%.2fx", tempoRate)) (target \(String(format: "%.1f", targetBPM)) BPM)")
        if pitchShiftSemitones == 0 {
            lines.append("Pitch shift: none")
        } else {
            lines.append("Pitch shift: \(pitchShiftSemitones > 0 ? "+" : "")\(String(format: "%.1f", pitchShiftSemitones)) semitones")
        }
        return lines.joined(separator: " · ")
    }

    init(acapella: Track, match: TrackMatch) {
        let vocalBPM = acapella.bpm ?? match.bpmCompatibility.referenceBPM ?? 120.0
        let target = match.bpmCompatibility.referenceBPM
            ?? match.instrumental.bpm
            ?? vocalBPM
        let rate = max(0.5, min(2.0, Float(target / vocalBPM)))
        tempoRate = rate
        targetBPM = target
        referenceBPM = vocalBPM

        if let vocalKey = acapella.key, let instKey = match.instrumental.key {
            pitchShiftSemitones = Double(vocalKey.signedSemitoneDifference(to: instKey))
        } else {
            pitchShiftSemitones = 0
        }
    }
}
