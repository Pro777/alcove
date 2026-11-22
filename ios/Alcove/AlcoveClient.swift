import Foundation

struct AlcoveClient: Sendable {
    private let session: URLSession
    private let decoder = JSONDecoder()
    private let encoder = JSONEncoder()

    init(session: URLSession = .shared) {
        self.session = session
    }

    func checkConnection(to instance: AlcoveInstance) async throws {
        let url = instance.baseURL.appending(path: "health")
        let (_, response) = try await session.data(from: url)
        try validate(response)
    }

    func search(
        instance: AlcoveInstance,
        query: String,
        mode: SearchMode,
        limit: Int = 10
    ) async throws -> AlcoveSearchResponse {
        let body = SearchRequest(query: query, k: limit, collections: nil, mode: mode.rawValue)

        let canonical = try await post(body, to: instance.baseURL.appending(path: "api/search"))
        if canonical.statusCode == 200 {
            if let response = try? decoder.decode(CanonicalResponse.self, from: canonical.data) {
                return response.normalized(fallbackMode: mode)
            }
            if let response = try? decoder.decode(LegacyResponse.self, from: canonical.data) {
                return response.normalized(fallbackMode: mode)
            }
            throw AlcoveClientError.invalidResponse
        }

        guard canonical.statusCode == 404 || canonical.statusCode == 405 else {
            throw AlcoveClientError.server(statusCode: canonical.statusCode)
        }

        let legacy = try await post(body, to: instance.baseURL.appending(path: "query"))
        guard legacy.statusCode == 200 else {
            throw AlcoveClientError.server(statusCode: legacy.statusCode)
        }
        do {
            return try decoder.decode(LegacyResponse.self, from: legacy.data).normalized(fallbackMode: mode)
        } catch {
            throw AlcoveClientError.invalidResponse
        }
    }

    private func post(_ body: SearchRequest, to url: URL) async throws -> (data: Data, statusCode: Int) {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.timeoutInterval = 20
        request.httpBody = try encoder.encode(body)

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw AlcoveClientError.invalidResponse
        }
        return (data, http.statusCode)
    }

    private func validate(_ response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse else {
            throw AlcoveClientError.invalidResponse
        }
        guard (200..<300).contains(http.statusCode) else {
            throw AlcoveClientError.server(statusCode: http.statusCode)
        }
    }
}

enum AlcoveClientError: LocalizedError, Equatable {
    case invalidResponse
    case server(statusCode: Int)

    var errorDescription: String? {
        switch self {
        case .invalidResponse:
            "This server returned a response Alcove could not read."
        case .server(let statusCode):
            "The Alcove server returned HTTP \(statusCode)."
        }
    }
}

private struct SearchRequest: Encodable {
    let query: String
    let k: Int
    let collections: [String]?
    let mode: String
}

private struct CanonicalResponse: Decodable {
    let mode: String?
    let results: [CanonicalResult]

    func normalized(fallbackMode: SearchMode) -> AlcoveSearchResponse {
        AlcoveSearchResponse(
            results: results.map(\.normalized),
            effectiveMode: mode.flatMap(SearchMode.init(rawValue:)) ?? fallbackMode,
            notice: nil
        )
    }
}

private struct CanonicalResult: Decodable {
    let id: String
    let title: String
    let excerpt: String
    let source: String
    let sourceURL: String?
    let collection: String
    let score: Double?
    let metadata: [String: String]

    enum CodingKeys: String, CodingKey {
        case id, title, excerpt, source, collection, score, metadata
        case sourceURL = "source_url"
    }

    var normalized: AlcoveSearchResult {
        AlcoveSearchResult(
            id: id,
            title: title,
            excerpt: excerpt,
            source: source,
            sourceURL: sourceURL.flatMap(URL.init(string:)),
            collection: collection,
            score: score,
            metadata: metadata
        )
    }
}

private struct LegacyResponse: Decodable {
    let ids: [[String]]?
    let documents: [[String]]?
    let metadatas: [[[String: JSONValue]]]?
    let distances: [[Double]]?
    let requestedMode: String?
    let searchMode: String?
    let notice: String?

    enum CodingKeys: String, CodingKey {
        case ids, documents, metadatas, distances, notice
        case requestedMode = "requested_mode"
        case searchMode = "search_mode"
    }

    func normalized(fallbackMode: SearchMode) -> AlcoveSearchResponse {
        let firstDocuments = documents?.first ?? []
        let firstIDs = ids?.first ?? []
        let firstMetadata = metadatas?.first ?? []
        let firstDistances = distances?.first ?? []

        let results = firstDocuments.indices.map { index in
            let metadataValues = index < firstMetadata.count ? firstMetadata[index] : [:]
            let metadata = metadataValues.mapValues(\.stringValue)
            let source = metadata["source"] ?? "Unknown source"
            let title = metadata["title"] ?? URL(fileURLWithPath: source).lastPathComponent
            let resultID = index < firstIDs.count ? firstIDs[index] : "\(source):\(index)"
            let sourceURLString = metadata["source_url"] ?? metadata["url"]
            let distance = index < firstDistances.count ? firstDistances[index] : nil

            return AlcoveSearchResult(
                id: resultID,
                title: title.isEmpty ? source : title,
                excerpt: firstDocuments[index],
                source: source,
                sourceURL: sourceURLString.flatMap(URL.init(string:)),
                collection: metadata["collection"] ?? "default",
                score: distance.map { $0 <= 1 ? 1 - $0 : $0 },
                metadata: metadata
            )
        }

        let effectiveMode = searchMode.flatMap(SearchMode.init(rawValue:))
            ?? requestedMode.flatMap(SearchMode.init(rawValue:))
            ?? fallbackMode
        return AlcoveSearchResponse(results: results, effectiveMode: effectiveMode, notice: notice)
    }
}
