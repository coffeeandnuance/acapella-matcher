import Foundation

struct ArchiveAudioItem: Identifiable, Hashable {
    let id: String
    let title: String
    let description: String?
    let creator: String?
    let year: String?
    let downloads: Int?
    let detailURL: URL
    let downloadURL: URL

    var subtitle: String {
        if let creator, let year {
            return "\(creator) · \(year)"
        }
        if let creator {
            return creator
        }
        if let year {
            return year
        }
        return "Archive.org"
    }
}

struct ArchiveOrgClient {
    enum Error: Swift.Error, LocalizedError {
        case invalidQuery
        case malformedURL
        case malformedResponse
        case transport(Swift.Error)

        var errorDescription: String? {
            switch self {
            case .invalidQuery:
                return "Enter a search phrase to query archive.org."
            case .malformedURL, .malformedResponse:
                return "archive.org responded with unexpected data."
            case .transport(let underlying):
                return underlying.localizedDescription
            }
        }
    }

    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    func searchAudio(query: String, page: Int = 1, rows: Int = 40) async throws -> [ArchiveAudioItem] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw Error.invalidQuery
        }

        guard var components = URLComponents(string: "https://archive.org/advancedsearch.php") else {
            throw Error.malformedURL
        }

        let baseQuery = "(\(trimmed)) AND mediatype:(audio)"
        components.queryItems = [
            URLQueryItem(name: "q", value: baseQuery),
            URLQueryItem(name: "fl[]", value: "identifier"),
            URLQueryItem(name: "fl[]", value: "title"),
            URLQueryItem(name: "fl[]", value: "description"),
            URLQueryItem(name: "fl[]", value: "creator"),
            URLQueryItem(name: "fl[]", value: "year"),
            URLQueryItem(name: "fl[]", value: "downloads"),
            URLQueryItem(name: "sort[]", value: "downloads desc"),
            URLQueryItem(name: "rows", value: "\(rows)"),
            URLQueryItem(name: "page", value: "\(page)"),
            URLQueryItem(name: "output", value: "json")
        ]

        guard let url = components.url else {
            throw Error.malformedURL
        }

        do {
            let (data, _) = try await session.data(from: url)
            let jsonObject = try JSONSerialization.jsonObject(with: data, options: [])
            guard
                let dictionary = jsonObject as? [String: Any],
                let response = dictionary["response"] as? [String: Any],
                let docs = response["docs"] as? [[String: Any]]
            else {
                throw Error.malformedResponse
            }

            return docs.compactMap { ArchiveAudioItem(json: $0) }
        } catch let decodingError as Error {
            throw decodingError
        } catch {
            throw Error.transport(error)
        }
    }
}

private extension ArchiveAudioItem {
    init?(json: [String: Any]) {
        guard
            let identifier = FlexibleJSON.string(from: json["identifier"]),
            let title = FlexibleJSON.string(from: json["title"])
        else {
            return nil
        }

        let encodedIdentifier = identifier.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? identifier
        guard
            let detailURL = URL(string: "https://archive.org/details/\(encodedIdentifier)"),
            let downloadURL = URL(string: "https://archive.org/download/\(encodedIdentifier)")
        else {
            return nil
        }

        self.id = identifier
        self.title = title
        self.description = FlexibleJSON.string(from: json["description"])
        self.creator = FlexibleJSON.string(from: json["creator"])
        self.year = FlexibleJSON.string(from: json["year"])
        self.downloads = FlexibleJSON.int(from: json["downloads"])
        self.detailURL = detailURL
        self.downloadURL = downloadURL
    }
}
