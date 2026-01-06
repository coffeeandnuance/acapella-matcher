import SwiftUI

@MainActor
final class ArchiveBrowserViewModel: ObservableObject {
    @Published var query: String = ""
    @Published var results: [ArchiveAudioItem] = []
    @Published var isLoading = false
    @Published var errorMessage: String?

    private let client = ArchiveOrgClient()
    private var searchTask: Task<Void, Never>?

    func search() {
        searchTask?.cancel()
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            errorMessage = "Type artist names, genres, or topics to search archive.org audio."
            results = []
            return
        }

        isLoading = true
        errorMessage = nil

        searchTask = Task { [weak self] in
            guard let self else { return }
            do {
                let fetched = try await client.searchAudio(query: trimmed)
                if Task.isCancelled { return }
                await MainActor.run {
                    self.results = fetched
                    self.isLoading = false
                    if fetched.isEmpty {
                        self.errorMessage = "No archive.org matches."
                    }
                }
            } catch {
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    self.results = []
                    self.isLoading = false
                    self.errorMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                }
            }
        }
    }
}

struct ArchiveBrowserView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @StateObject private var viewModel = ArchiveBrowserViewModel()
    @FocusState private var queryFieldFocused: Bool

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Text("Browse archive.org Audio")
                    .font(.title2).bold()
                    .frame(maxWidth: .infinity, alignment: .leading)

                HStack(spacing: 8) {
                    TextField("e.g. \"radio address\", \"classic soul\"", text: $viewModel.query)
                        .textFieldStyle(.roundedBorder)
                        .focused($queryFieldFocused)
                        .onSubmit { viewModel.search() }
                    Button {
                        viewModel.search()
                    } label: {
                        Label("Search", systemImage: "magnifyingglass")
                    }
                    .keyboardShortcut(.defaultAction)
                }

                if viewModel.isLoading {
                    ProgressView("Searching archive.org…")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                if let message = viewModel.errorMessage {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                List(viewModel.results) { item in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(item.title)
                            .font(.headline)
                        Text(item.subtitle)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        if let desc = item.description {
                            Text(desc)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .lineLimit(3)
                        }
                        HStack(spacing: 12) {
                            Button("Open Detail Page") {
                                openURL(item.detailURL)
                            }
                            Button("Browse Downloads") {
                                openURL(item.downloadURL)
                            }
                        }
                        .buttonStyle(.link)
                    }
                    .padding(.vertical, 6)
                }
                .listStyle(.inset)
            }
            .padding()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") {
                        dismiss()
                    }
                }
            }
            .onAppear {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                    queryFieldFocused = true
                }
            }
        }
        .frame(minWidth: 600, minHeight: 500)
    }
}
