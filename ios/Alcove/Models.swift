import Foundation

struct AlcoveInstance: Codable, Hashable, Identifiable, Sendable {
    let id: UUID
    var name: String
    var baseURL: URL
    var isDemo: Bool

    static let congressDemo = AlcoveInstance(
        id: UUID(uuidString: "E0122A40-7D98-4D15-A949-DB32A0EE684F")!,
        name: "Congress",
        baseURL: URL(string: "https://congress.alcove.software")!,
        isDemo: true
    )
}

enum SearchMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case semantic
    case keyword
    case hybrid

    var id: String { rawValue }
    var label: String { rawValue.capitalized }
}

struct AlcoveSearchResult: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let excerpt: String
    let source: String
    let sourceURL: URL?
    let collection: String
    let score: Double?
    let metadata: [String: String]
}

struct AlcoveSearchResponse: Sendable {
    let results: [AlcoveSearchResult]
    let effectiveMode: SearchMode
    let notice: String?
}

enum ConnectionState: Equatable, Sendable {
    case unchecked
    case checking
    case connected
    case failed(String)

    var label: String {
        switch self {
        case .unchecked: "Not checked"
        case .checking: "Checking…"
        case .connected: "Connected"
        case .failed: "Unavailable"
        }
    }
}

enum JSONValue: Decodable, Sendable {
    case string(String)
    case number(Double)
    case bool(Bool)
    case object([String: JSONValue])
    case array([JSONValue])
    case null

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Double.self) {
            self = .number(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode([String: JSONValue].self) {
            self = .object(value)
        } else if let value = try? container.decode([JSONValue].self) {
            self = .array(value)
        } else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Unsupported JSON value")
        }
    }

    var stringValue: String {
        switch self {
        case .string(let value): value
        case .number(let value): value.rounded() == value ? String(Int(value)) : String(value)
        case .bool(let value): String(value)
        case .object, .array, .null: ""
        }
    }
}
