import Foundation
import Observation

@MainActor
@Observable
final class AppModel {
    var instance: AlcoveInstance
    var connectionState: ConnectionState = .unchecked
    var query = ""
    var mode: SearchMode = .hybrid
    var results: [AlcoveSearchResult] = []
    var notice: String?
    var errorMessage: String?
    var isSearching = false

    private let client: AlcoveClient
    private let defaults: UserDefaults
    private let instanceKey = "selectedAlcoveInstance"

    init(client: AlcoveClient = AlcoveClient(), defaults: UserDefaults = .standard) {
        self.client = client
        self.defaults = defaults
        if let data = defaults.data(forKey: instanceKey),
           let saved = try? JSONDecoder().decode(AlcoveInstance.self, from: data) {
            instance = saved
        } else {
            instance = .congressDemo
        }
    }

    func checkConnection() async {
        connectionState = .checking
        do {
            try await client.checkConnection(to: instance)
            connectionState = .connected
        } catch {
            connectionState = .failed(error.localizedDescription)
        }
    }

    func search() async {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        isSearching = true
        errorMessage = nil
        notice = nil
        defer { isSearching = false }

        do {
            let response = try await client.search(instance: instance, query: trimmed, mode: mode)
            results = response.results
            mode = response.effectiveMode
            notice = response.notice
            connectionState = .connected
        } catch {
            errorMessage = error.localizedDescription
            results = []
        }
    }

    func selectCongressDemo() {
        apply(instance: .congressDemo)
    }

    func saveCustomInstance(name: String, urlText: String) throws {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedURL = urlText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmedURL),
              let scheme = url.scheme?.lowercased(),
              ["http", "https"].contains(scheme),
              url.host != nil else {
            throw InstanceValidationError.invalidURL
        }
        let instance = AlcoveInstance(
            id: UUID(),
            name: trimmedName.isEmpty ? (url.host ?? "Alcove") : trimmedName,
            baseURL: url,
            isDemo: false
        )
        apply(instance: instance)
    }

    private func apply(instance: AlcoveInstance) {
        self.instance = instance
        connectionState = .unchecked
        results = []
        notice = nil
        errorMessage = nil
        if let data = try? JSONEncoder().encode(instance) {
            defaults.set(data, forKey: instanceKey)
        }
    }
}

enum InstanceValidationError: LocalizedError {
    case invalidURL

    var errorDescription: String? {
        "Enter a complete http:// or https:// address."
    }
}
