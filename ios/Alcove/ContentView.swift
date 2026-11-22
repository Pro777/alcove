import SwiftUI

struct ContentView: View {
    @Bindable var model: AppModel
    @State private var showingConnections = false

    var body: some View {
        NavigationStack {
            Group {
                if model.results.isEmpty && !model.isSearching && model.errorMessage == nil {
                    emptyState
                } else {
                    resultsList
                }
            }
            .navigationTitle("Alcove")
            .searchable(text: $model.query, prompt: "Search documents")
            .searchSuggestions {
                if model.instance.isDemo {
                    ForEach(Self.demoQueries, id: \.self) { suggestion in
                        Text(suggestion).searchCompletion(suggestion)
                    }
                }
            }
            .onSubmit(of: .search) {
                Task { await model.search() }
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    ConnectionBadge(instance: model.instance, state: model.connectionState)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Connections", systemImage: "externaldrive.connected.to.line.below") {
                        showingConnections = true
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                searchControls
            }
            .sheet(isPresented: $showingConnections) {
                ConnectionSettingsView(model: model)
            }
            .task(id: model.instance.id) {
                await model.checkConnection()
            }
        }
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label("Search your Alcove", systemImage: "text.magnifyingglass")
        } description: {
            Text(model.instance.isDemo
                 ? "Connected to a public corpus of federal bill summaries from the 113th–118th Congress."
                 : "Enter a phrase to find matching excerpts in \(model.instance.name).")
        } actions: {
            if model.instance.isDemo {
                Button("Try “rural broadband”") {
                    model.query = "rural broadband"
                    Task { await model.search() }
                }
                .buttonStyle(.borderedProminent)
            }
        }
    }

    private var resultsList: some View {
        List {
            if let notice = model.notice {
                Section {
                    Label(notice, systemImage: "info.circle")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }

            if let error = model.errorMessage {
                Section {
                    Label(error, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.red)
                }
            }

            Section("\(model.results.count) results") {
                ForEach(model.results) { result in
                    NavigationLink(value: result) {
                        ResultRow(result: result)
                    }
                }
            }
        }
        .navigationDestination(for: AlcoveSearchResult.self) { result in
            ResultDetailView(result: result)
        }
        .overlay {
            if model.isSearching {
                ProgressView("Searching…")
                    .padding()
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
            }
        }
    }

    private var searchControls: some View {
        VStack(spacing: 10) {
            Picker("Search mode", selection: $model.mode) {
                ForEach(SearchMode.allCases) { mode in
                    Text(mode.label).tag(mode)
                }
            }
            .pickerStyle(.segmented)

            Button {
                Task { await model.search() }
            } label: {
                Label(model.isSearching ? "Searching…" : "Search", systemImage: "magnifyingglass")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(model.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || model.isSearching)
        }
        .padding()
        .background(.bar)
    }

    private static let demoQueries = [
        "rural broadband",
        "veterans health care",
        "wildfire prevention",
        "small business grants"
    ]
}

private struct ConnectionBadge: View {
    let instance: AlcoveInstance
    let state: ConnectionState

    var body: some View {
        Image(systemName: "circle.fill")
            .font(.caption)
            .foregroundStyle(color)
            .accessibilityLabel("\(instance.name), \(state.label)")
    }

    private var color: Color {
        switch state {
        case .unchecked: .secondary
        case .checking: .orange
        case .connected: .green
        case .failed: .red
        }
    }
}

private struct ResultRow: View {
    let result: AlcoveSearchResult

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(result.title)
                .font(.headline)
                .lineLimit(2)
            Text(result.excerpt)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(4)
            HStack {
                Text(result.collection)
                Spacer()
                if let score = result.score {
                    Text(score.formatted(.number.precision(.fractionLength(3))))
                        .monospacedDigit()
                }
            }
            .font(.caption)
            .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 4)
    }
}

private struct ResultDetailView: View {
    let result: AlcoveSearchResult

    var body: some View {
        List {
            Section {
                Text(result.excerpt)
                    .textSelection(.enabled)
            }

            Section("Source") {
                LabeledContent("Collection", value: result.collection)
                LabeledContent("Source", value: result.source)
                if let score = result.score {
                    LabeledContent("Score", value: score.formatted(.number.precision(.fractionLength(3))))
                }
                if let sourceURL = result.sourceURL {
                    Link("Open original", destination: sourceURL)
                }
            }

            if !result.metadata.isEmpty {
                Section("Metadata") {
                    ForEach(result.metadata.keys.sorted(), id: \.self) { key in
                        LabeledContent(key.replacingOccurrences(of: "_", with: " ").capitalized) {
                            Text(result.metadata[key] ?? "")
                                .multilineTextAlignment(.trailing)
                                .textSelection(.enabled)
                        }
                    }
                }
            }
        }
        .navigationTitle(result.title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct ConnectionSettingsView: View {
    @Bindable var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var urlText = ""
    @State private var validationMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Demo") {
                    Button {
                        model.selectCongressDemo()
                        dismiss()
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Congress Alcove")
                            Text("Public federal bill-summary demo")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                Section("Your Alcove") {
                    TextField("Name", text: $name)
                    TextField("https://alcove.example", text: $urlText)
                        .textInputAutocapitalization(.never)
                        .keyboardType(.URL)
                        .autocorrectionDisabled()
                    if let validationMessage {
                        Text(validationMessage)
                            .foregroundStyle(.red)
                    }
                    Button("Connect") {
                        do {
                            try model.saveCustomInstance(name: name, urlText: urlText)
                            dismiss()
                        } catch {
                            validationMessage = error.localizedDescription
                        }
                    }
                }

                Section("Privacy") {
                    Text("The app sends each search only to the Alcove server you select. It has no account, analytics, advertising, or cloud storage.")
                }
            }
            .navigationTitle("Connections")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .onAppear {
                if !model.instance.isDemo {
                    name = model.instance.name
                    urlText = model.instance.baseURL.absoluteString
                }
            }
        }
    }
}
