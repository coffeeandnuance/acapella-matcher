import Foundation

enum TrackType: String, Codable, CaseIterable {
    case acapella
    case instrumental

    var label: String {
        switch self {
        case .acapella: return "Acapellas"
        case .instrumental: return "Instrumentals"
        }
    }
}

struct Track: Identifiable, Hashable {
    let id: UUID
    let url: URL
    let title: String
    let artist: String?
    let bpm: Double?
    let key: MusicalKey?
    let type: TrackType

    init(
        id: UUID = UUID(),
        url: URL,
        title: String,
        artist: String?,
        bpm: Double?,
        key: MusicalKey?,
        type: TrackType
    ) {
        self.id = id
        self.url = url
        self.title = title
        self.artist = artist
        self.bpm = bpm
        self.key = key
        self.type = type
    }

    var displayName: String {
        if let artist, !artist.isEmpty {
            return "\(artist) – \(title)"
        }
        return title
    }

    var fileName: String {
        url.deletingPathExtension().lastPathComponent
    }

    func updating(bpm newBPM: Double? = nil, key newKey: MusicalKey? = nil) -> Track {
        Track(
            id: id,
            url: url,
            title: title,
            artist: artist,
            bpm: newBPM ?? bpm,
            key: newKey ?? key,
            type: type
        )
    }
}

struct TrackMatch: Identifiable {
    let id = UUID()
    let instrumental: Track
    let keyCompatibility: KeyCompatibility
    let bpmCompatibility: BPMCompatibility
    let matchScore: Double
}

struct BPMCompatibility {
    enum Mode: String {
        case direct = "Direct"
        case doubleTime = "Double Time"
        case halfTime = "Half Time"
        case unknown = "Unknown"
    }

    let mode: Mode
    let bpmDifference: Double?
    let tempoAdjustmentPercent: Double?
    let referenceBPM: Double?
    let isCompatible: Bool

    var score: Double {
        guard isCompatible else { return 2.0 }
        switch mode {
        case .direct:
            guard let diff = bpmDifference else { return 0.35 }
            return min(diff / 4.0, 0.45)
        case .halfTime, .doubleTime:
            return 0.65
        case .unknown:
            return 0.75
        }
    }

    var summary: String {
        switch mode {
        case .direct:
            if let diff = bpmDifference, let percent = tempoAdjustmentPercent?.rounded(toPlaces: 1) {
                if abs(diff) < 0.1 {
                    return "Match at \(formatted(bpm: referenceBPM)) BPM (no stretch)"
                }
                return "Match at \(formatted(bpm: referenceBPM)) BPM (\(percent.formatSigned())%)"
            }
            return "Match at \(formatted(bpm: referenceBPM)) BPM"
        case .doubleTime:
            return "Double time pairing (x2) → target \(formatted(bpm: referenceBPM)) BPM"
        case .halfTime:
            return "Half time pairing (÷2) → target \(formatted(bpm: referenceBPM)) BPM"
        case .unknown:
            return "Missing BPM data"
        }
    }

    private func formatted(bpm: Double?) -> String {
        guard let bpm else { return "—" }
        return String(format: "%.1f", bpm)
    }
}

enum KeyCompatibility: String {
    case exact = "Perfect"
    case parallel = "Parallel"
    case relative = "Relative"
    case fourthFifth = "Fourth/Fifth"
    case close = "Close"
    case unknown = "Unknown"
    case distant = "Distant"

    var isAcceptable: Bool { self != .distant }

    var score: Double {
        switch self {
        case .exact: return 0.0
        case .parallel: return 0.2
        case .relative: return 0.25
        case .fourthFifth: return 0.35
        case .close: return 0.5
        case .unknown: return 0.65
        case .distant: return 1.5
        }
    }
}

struct MusicalKey: Hashable, Identifiable {
    enum Mode: String {
        case major
        case minor

        var label: String {
            switch self {
            case .major: return "Major"
            case .minor: return "Minor"
            }
        }
    }

    private static let pitchNames = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]

    static let camelotMajor: [Int: String] = [
        11: "1B",
        6: "2B",
        1: "3B",
        8: "4B",
        3: "5B",
        10: "6B",
        5: "7B",
        0: "8B",
        7: "9B",
        2: "10B",
        9: "11B",
        4: "12B"
    ]

    static let camelotMinor: [Int: String] = [
        8: "1A",
        3: "2A",
        10: "3A",
        5: "4A",
        0: "5A",
        7: "6A",
        2: "7A",
        9: "8A",
        4: "9A",
        11: "10A",
        6: "11A",
        1: "12A"
    ]

    let pitchClass: Int
    let mode: Mode

    init(pitchClass: Int, mode: Mode) {
        let wrapped = (pitchClass % 12 + 12) % 12
        self.pitchClass = wrapped
        self.mode = mode
    }

    var id: String { "\(pitchClass)-\(mode.rawValue)" }

    var symbol: String {
        Self.pitchNames[pitchClass]
    }

    var displayName: String {
        "\(symbol) \(mode.label)"
    }

    var camelotCode: String? {
        switch mode {
        case .major:
            return Self.camelotMajor[pitchClass]
        case .minor:
            return Self.camelotMinor[pitchClass]
        }
    }

    func relative() -> MusicalKey {
        switch mode {
        case .major:
            return MusicalKey(pitchClass: pitchClass &- 3, mode: .minor)
        case .minor:
            return MusicalKey(pitchClass: pitchClass &+ 3, mode: .major)
        }
    }

    func parallel() -> MusicalKey {
        MusicalKey(pitchClass: pitchClass, mode: mode == .major ? .minor : .major)
    }

    func semitoneDistance(to other: MusicalKey) -> Int {
        let diff = abs(pitchClass - other.pitchClass)
        return min(diff, 12 - diff)
    }

    func signedSemitoneDifference(to other: MusicalKey) -> Int {
        var diff = other.pitchClass - pitchClass
        diff = (diff % 12 + 12) % 12
        if diff > 6 {
            diff -= 12
        }
        return diff
    }

    func isCircleNeighbour(of other: MusicalKey) -> Bool {
        let diff = semitoneDistance(to: other)
        return diff == 5 || diff == 7
    }
}

enum MusicalKeyParser {
    private static let baseNotes: [String: Int] = [
        "C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11
    ]

    private static let camelotLookup: [String: MusicalKey] = {
        var map: [String: MusicalKey] = [:]
        for (pitch, code) in MusicalKey.camelotMajor {
            map[code] = MusicalKey(pitchClass: pitch, mode: .major)
        }
        for (pitch, code) in MusicalKey.camelotMinor {
            map[code] = MusicalKey(pitchClass: pitch, mode: .minor)
        }
        return map
    }()

    static func parse(from raw: String) -> MusicalKey? {
        let cleaned = raw
            .replacingOccurrences(of: "♭", with: "b")
            .replacingOccurrences(of: "♯", with: "#")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard !cleaned.isEmpty else { return nil }
        if let camelot = matchCamelot(in: cleaned) {
            return camelot
        }
        if let fromWords = matchSpelledKey(in: cleaned) {
            return fromWords
        }
        return nil
    }

    private static func matchCamelot(in text: String) -> MusicalKey? {
        let pattern = #"(?i)\b(1[0-2]|[1-9])[AB]\b"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else {
            return nil
        }

        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, options: [], range: range) else {
            return nil
        }

        if let matchRange = Range(match.range, in: text) {
            let token = text[matchRange].uppercased()
            return camelotLookup[token]
        }
        return nil
    }

    private static func matchSpelledKey(in text: String) -> MusicalKey? {
        let pattern = #"(?i)\b([A-G])([#b]?)(?:\s|-)?(MAJ|MAJOR|MIN|MINOR|M)?\b"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else {
            return nil
        }

        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, options: [], range: range),
              let noteRange = Range(match.range(at: 1), in: text) else {
            return nil
        }

        let note = String(text[noteRange]).uppercased()
        let accidental: String
        if let accRange = Range(match.range(at: 2), in: text) {
            accidental = String(text[accRange]).lowercased()
        } else {
            accidental = ""
        }

        let qualifier: String
        if let qRange = Range(match.range(at: 3), in: text) {
            qualifier = String(text[qRange]).lowercased()
        } else {
            qualifier = ""
        }

        guard var pitch = baseNotes[note] else { return nil }
        if accidental == "#" {
            pitch += 1
        } else if accidental == "b" {
            pitch -= 1
        }

        let mode: MusicalKey.Mode
        if qualifier.isEmpty {
            mode = .major
        } else if qualifier.contains("maj") {
            mode = .major
        } else if qualifier.contains("min") || qualifier == "m" {
            mode = .minor
        } else {
            mode = .major
        }

        return MusicalKey(pitchClass: pitch, mode: mode)
    }
}

extension Double {
    func rounded(toPlaces places: Int) -> Double {
        let divisor = pow(10.0, Double(places))
        return (self * divisor).rounded() / divisor
    }

    func formatSigned() -> String {
        if self >= 0 {
            return "+\(String(format: "%.1f", self))"
        }
        return String(format: "%.1f", self)
    }
}
