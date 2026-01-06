import Foundation
import Combine

@MainActor
final class TrackLibrary: ObservableObject {
    @Published private(set) var acapellas: [Track] = []
    @Published private(set) var instrumentals: [Track] = []
    @Published private(set) var matches: [Track.ID: [TrackMatch]] = [:]

    @Published private(set) var statusMessage: String = "Pick an Acapella and Instrumental folder to begin."
    @Published private(set) var lastUpdated: Date?
    @Published private(set) var acapellaFolderLabel: String = "Not selected"
    @Published private(set) var instrumentalFolderLabel: String = "Not selected"
    @Published private(set) var isBusy: Bool = false
    private var inflightTasks = 0
    private let loader = TrackLoader()
    private let matchEngine = MatchEngine()
    private let metadataService = InstrumentalMetadataService()
    private let defaults = UserDefaults.standard

    private enum PersistenceKey {
        static let acapellaFolder = "AcapellaFolderURL"
        static let instrumentalFolder = "InstrumentalFolderURL"
    }

    init() {
        restoreSavedFolders()
    }

    func importFolder(at folderURL: URL, type: TrackType) {
        inflightTasks += 1
        isBusy = true
        statusMessage = "Scanning \(folderURL.lastPathComponent)…"
        let resolvedURL = folderURL

        Task.detached { [weak self] in
            guard let self else { return }
            let tracks = self.loader.loadTracks(in: resolvedURL, type: type)
            await MainActor.run {
                self.applyLoadedTracks(tracks, folderURL: resolvedURL, type: type)
            }
        }
    }

    func loadMockData() {
        let base = URL(fileURLWithPath: "/tmp")
        acapellas = [
            Track(
                url: base.appendingPathComponent("Vox1.mp3"),
                title: "Hold Me (Acapella)",
                artist: "Raya Vox",
                bpm: 124,
                key: MusicalKey(pitchClass: 9, mode: .minor),
                type: .acapella
            ),
            Track(
                url: base.appendingPathComponent("Vox2.mp3"),
                title: "Sunrise Anthem",
                artist: "Nova Sky",
                bpm: 128,
                key: MusicalKey(pitchClass: 0, mode: .major),
                type: .acapella
            )
        ]

        instrumentals = [
            Track(
                url: base.appendingPathComponent("Inst1.mp3"),
                title: "City Lights",
                artist: "Echo Plaza",
                bpm: 124,
                key: MusicalKey(pitchClass: 9, mode: .minor),
                type: .instrumental
            ),
            Track(
                url: base.appendingPathComponent("Inst2.mp3"),
                title: "Golden Hour",
                artist: "Analog Drift",
                bpm: 126,
                key: MusicalKey(pitchClass: 2, mode: .major),
                type: .instrumental
            ),
            Track(
                url: base.appendingPathComponent("Inst3.mp3"),
                title: "Mirage",
                artist: "Pulse Theory",
                bpm: 64,
                key: MusicalKey(pitchClass: 9, mode: .minor),
                type: .instrumental
            )
        ]

        statusMessage = "Loaded mock data set."
        acapellaFolderLabel = "Mock Data"
        instrumentalFolderLabel = "Mock Data"
        lastUpdated = Date()
        recomputeMatches()
    }

    func track(with id: Track.ID?) -> Track? {
        guard let id else { return nil }
        return acapellas.first { $0.id == id }
    }

    func matches(for track: Track?) -> [TrackMatch] {
        guard let track else { return [] }
        return matches[track.id] ?? []
    }

    private func applyLoadedTracks(_ tracks: [Track], folderURL: URL, type: TrackType) {
        switch type {
        case .acapella:
            acapellas = tracks
            acapellaFolderLabel = folderURL.lastPathComponent
            defaults.set(folderURL, forKey: PersistenceKey.acapellaFolder)
        case .instrumental:
            instrumentals = tracks
            instrumentalFolderLabel = folderURL.lastPathComponent
            defaults.set(folderURL, forKey: PersistenceKey.instrumentalFolder)
            fetchOnlineMetadata(for: tracks)
        }

        lastUpdated = Date()
        inflightTasks = max(0, inflightTasks - 1)
        isBusy = inflightTasks > 0
        statusMessage = summary(for: type, count: tracks.count)
        recomputeMatches()
    }

    private func summary(for type: TrackType, count: Int) -> String {
        let noun = type == .acapella ? "acapellas" : "instrumentals"
        return "Loaded \(count) \(noun)."
    }

    private func recomputeMatches() {
        matches = matchEngine.buildMatches(acapellas: acapellas, instrumentals: instrumentals)
    }

    private func restoreSavedFolders() {
        if let acapellaURL = defaults.url(forKey: PersistenceKey.acapellaFolder) {
            importFolder(at: acapellaURL, type: .acapella)
        }
        if let instrumentalURL = defaults.url(forKey: PersistenceKey.instrumentalFolder) {
            importFolder(at: instrumentalURL, type: .instrumental)
        }
    }

    private func fetchOnlineMetadata(for tracks: [Track]) {
        for track in tracks where track.bpm == nil || track.key == nil {
            Task {
                if let result = await metadataService.lookupMetadata(for: track) {
                    await MainActor.run {
                        self.applyMetadata(result, to: track)
                    }
                }
            }
        }
    }

    private func applyMetadata(_ result: TrackMetadataResult, to track: Track) {
        var updated = track
        if let bpm = result.bpm, bpm != track.bpm {
            updated = updated.updating(bpm: bpm)
        }
        if let key = result.key, key != track.key {
            updated = updated.updating(key: key)
        }

        guard updated.bpm != track.bpm || updated.key != track.key else { return }

        instrumentals = instrumentals.map { $0.id == track.id ? updated : $0 }
        statusMessage = "Fetched metadata for \(track.title)."
        recomputeMatches()
    }
}

struct TrackLoader: Sendable {
    private let allowedExtensions: Set<String> = ["mp3", "wav", "wave", "aiff", "aif", "flac", "m4a"]

    func loadTracks(in folderURL: URL, type: TrackType) -> [Track] {
        let fileManager = FileManager.default
        guard let enumerator = fileManager.enumerator(
            at: folderURL,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) else {
            return []
        }

        var urls: [URL] = []
        for case let fileURL as URL in enumerator {
            guard allowedExtensions.contains(fileURL.pathExtension.lowercased()) else { continue }
            urls.append(fileURL)
        }

        return urls.compactMap { buildTrack(for: $0, type: type) }
            .sorted(by: { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending })
    }

    private func buildTrack(for url: URL, type: TrackType) -> Track? {
        let fileName = url.deletingPathExtension().lastPathComponent
        let heuristic = MetadataHeuristics(fileName: fileName)
        let pieces = heuristic.artistAndTitle()

        return Track(
            url: url,
            title: pieces.title,
            artist: pieces.artist,
            bpm: heuristic.inferredBPM(),
            key: heuristic.inferredKey(),
            type: type
        )
    }
}

struct MetadataHeuristics {
    private let fileName: String

    init(fileName: String) {
        self.fileName = fileName
    }

    func artistAndTitle() -> (artist: String?, title: String) {
        let cleaned = fileName.replacingOccurrences(of: "_", with: " ")
        let segments = cleaned.split(separator: "-", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
        if segments.count == 2 {
            return (artist: segments[0], title: segments[1])
        } else {
            return (artist: nil, title: cleaned)
        }
    }

    func inferredBPM() -> Double? {
        guard let regex = try? NSRegularExpression(pattern: #"(?i)\b(\d{2,3}(?:\.\d)?)\s*(?:bpm)?\b"#, options: []) else {
            return nil
        }
        let range = NSRange(fileName.startIndex..<fileName.endIndex, in: fileName)
        let matches = regex.matches(in: fileName, options: [], range: range)
        for match in matches.reversed() {
            guard let bpmRange = Range(match.range(at: 1), in: fileName) else { continue }
            let value = Double(fileName[bpmRange])
            if let value, value >= 60, value <= 200 {
                return value
            }
        }
        return nil
    }

    func inferredKey() -> MusicalKey? {
        MusicalKeyParser.parse(from: fileName)
    }
}
