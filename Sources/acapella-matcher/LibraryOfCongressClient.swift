import Foundation

struct LocAudioItem: Identifiable, Hashable {
    let id: String
    let title: String
    let description: String?
    let date: String?
    let duration: String?
    let subjects: [String]
    let format: [String]
    let detailURL: URL
    let downloadURL: URL?

    var shortDescription: String {
        if let description, !description.isEmpty {
            return description
        }
        if let date {
            return "Date: \(date)"
        }
        return "No description available."
    }
}

struct LibraryOfCongressClient {
    enum Error: Swift.Error, LocalizedError {
        case invalidQuery
        case malformedResponse
        case transport(Swift.Error)

        var errorDescription: String? {
            switch self {
            case .invalidQuery:
                return "Please type at least one character."
            case .malformedResponse:
                return "Library of Congress responded with unexpected data."
            case .transport(let underlying):
                return underlying.localizedDescription
            }
        }
    }

    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    func searchAudio(query: String, page: Int = 1) async throws -> [LocAudioItem] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw Error.invalidQuery
        }

        guard var components = URLComponents(string: "https://www.loc.gov/audio/") else {
            throw Error.malformedResponse
        }
        components.queryItems = [
            URLQueryItem(name: "q", value: trimmed),
            URLQueryItem(name: "fo", value: "json"),
            URLQueryItem(name: "at", value: "results"),
            URLQueryItem(name: "sp", value: "\(page)")
        ]

        guard let url = components.url else {
            throw Error.malformedResponse
        }

        do {
            let (data, _) = try await session.data(from: url)
            let jsonObject = try JSONSerialization.jsonObject(with: data, options: [])
            guard let dictionary = jsonObject as? [String: Any],
                  let results = dictionary["results"] as? [[String: Any]] else {
                throw Error.malformedResponse
            }
            return results.compactMap { LocAudioItem(json: $0) }
        } catch let decodingError as Error {
            throw decodingError
        } catch {
            throw Error.transport(error)
        }
    }
}

private extension LocAudioItem {
    init?(json: [String: Any]) {
        guard
            let id = FlexibleJSON.string(from: json["id"]),
            let title = FlexibleJSON.string(from: json["title"]),
            let urlString = FlexibleJSON.string(from: json["url"]),
            let detailURL = URL(string: urlString)
        else {
            return nil
        }

        self.id = id
        self.title = title
        self.description = FlexibleJSON.string(from: json["description"])
        self.date = FlexibleJSON.string(from: json["date"])
        self.duration = FlexibleJSON.string(from: json["duration"])
        self.subjects = FlexibleJSON.stringArray(from: json["subject"])
        self.format = FlexibleJSON.stringArray(from: json["format"])
        self.detailURL = detailURL

        if let downloadString = FlexibleJSON.string(from: json["download"]),
           let downloadURL = URL(string: downloadString) {
            self.downloadURL = downloadURL
        } else {
            self.downloadURL = nil
        }
    }
}
