import Foundation

struct TrackMetadataResult {
    let bpm: Double?
    let key: MusicalKey?
}

actor InstrumentalMetadataService {
    private var cache: [String: TrackMetadataResult] = [:]
    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    func lookupMetadata(for track: Track) async -> TrackMetadataResult? {
        guard let artist = track.artist, !artist.isEmpty else { return nil }
        let token = cacheKey(artist: artist, title: track.title)
        if let cached = cache[token] {
            return cached
        }

        guard let requestURL = buildRequestURL(artist: artist, title: track.title) else {
            return nil
        }

        do {
            let (data, _) = try await session.data(from: requestURL)
            if let result = parseResponse(data: data) {
                cache[token] = result
                return result
            }
        } catch {
            // Ignore network errors for now; the UI will keep heuristics.
        }
        return nil
    }

    private func cacheKey(artist: String, title: String) -> String {
        "\(artist.lowercased())::\(title.lowercased())"
    }

    private func buildRequestURL(artist: String, title: String) -> URL? {
        var components = URLComponents(string: "https://theaudiodb.com/api/v1/json/2/searchtrack.php")
        components?.queryItems = [
            URLQueryItem(name: "s", value: artist),
            URLQueryItem(name: "t", value: title)
        ]
        return components?.url
    }

    private func parseResponse(data: Data) -> TrackMetadataResult? {
        guard
            let json = try? JSONSerialization.jsonObject(with: data, options: []) as? [String: Any],
            let trackArray = json["track"] as? [[String: Any]],
            let first = trackArray.first
        else {
            return nil
        }

        let bpmString = first["intTempo"]
        let keyString = first["strKey"]

        var bpm: Double?
        if let str = bpmString as? String {
            bpm = Double(str)
        } else if let num = bpmString as? Double {
            bpm = num
        } else if let num = bpmString as? Int {
            bpm = Double(num)
        }

        let key: MusicalKey?
        if let keyRaw = keyString as? String {
            key = MusicalKeyParser.parse(from: keyRaw)
        } else {
            key = nil
        }

        if bpm == nil, key == nil {
            return nil
        }

        return TrackMetadataResult(bpm: bpm, key: key)
    }
}
