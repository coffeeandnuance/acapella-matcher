import SwiftUI

@MainActor
final class LocBrowserViewModel: ObservableObject {
    @Published var query: String = ""
    @Published var results: [LocAudioItem] = []
    @Published var isLoading: Bool = false
    @Published var errorMessage: String?

    private let client = LibraryOfCongressClient()
    private var activeTask: Task<Void, Never>?

    func search() {
        activeTask?.cancel()
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            errorMessage = "Type a keyword to search Library of Congress audio."
            results = []
            return
        }

        isLoading = true
        errorMessage = nil

        activeTask = Task { [weak self] in
            guard let self else { return }
            do {
                let fetched = try await client.searchAudio(query: trimmed)
                if Task.isCancelled { return }
                await MainActor.run {
                    self.results = fetched
                    self.isLoading = false
                    if fetched.isEmpty {
                        self.errorMessage = "No matches. Try another phrase."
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

struct LocBrowserView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @StateObject private var viewModel = LocBrowserViewModel()
    @FocusState private var queryFieldFocused: Bool

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Text("Browse Library of Congress Audio")
                    .font(.title2).bold()
                    .frame(maxWidth: .infinity, alignment: .leading)

                HStack(spacing: 8) {
                    TextField("Search speeches, music, etc.", text: $viewModel.query)
                        .textFieldStyle(.roundedBorder)
                        .focused($queryFieldFocused)
                        .onSubmit {
                            viewModel.search()
                        }
                    Button {
                        viewModel.search()
                    } label: {
                        Label("Search", systemImage: "magnifyingglass")
                    }
                    .keyboardShortcut(.defaultAction)
                }

                if viewModel.isLoading {
                    ProgressView("Searching…")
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
                        HStack(spacing: 8) {
                            if let date = item.date {
                                InlineTag(text: date)
                            }
                            if let duration = item.duration, !duration.isEmpty {
                                InlineTag(text: duration)
                            }
                        }
                        Text(item.shortDescription)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(3)
                        HStack(spacing: 12) {
                            Button("Open Detail Page") {
                                openURL(item.detailURL)
                            }
                            if let downloadURL = item.downloadURL {
                                Button("Download Audio") {
                                    openURL(downloadURL)
                                }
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

private struct InlineTag: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.caption)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(
                Capsule()
                    .fill(.gray.opacity(0.15))
            )
    }
}
