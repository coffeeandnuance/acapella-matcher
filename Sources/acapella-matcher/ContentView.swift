import SwiftUI
import UniformTypeIdentifiers
#if canImport(AppKit)
import AppKit
#endif

struct ContentView: View {
    @EnvironmentObject private var library: TrackLibrary
    @State private var selectedAcapellaID: Track.ID?
    @State private var pickAcapellaFolder = false
    @State private var pickInstrumentalFolder = false
    @State private var activeSheet: AuxiliarySheet?
    @State private var importerError: String?

    var body: some View {
        NavigationSplitView {
            sidebar
                .navigationSplitViewColumnWidth(min: 320, ideal: 360, max: 420)
        } detail: {
            detailView
        }
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .loc:
                LocBrowserView()
            case .archive:
                ArchiveBrowserView()
            }
        }
        .alert("Import Error", isPresented: Binding<Bool>(
            get: { importerError != nil },
            set: { newValue in
                if !newValue { importerError = nil }
            }
        )) {
            Button("OK", role: .cancel) {
                importerError = nil
            }
        } message: {
            Text(importerError ?? "")
        }
        .onChange(of: library.acapellas) { newValue in
            if selectedAcapellaID == nil {
                selectedAcapellaID = newValue.first?.id
            } else if let selected = selectedAcapellaID, !newValue.contains(where: { $0.id == selected }) {
                selectedAcapellaID = newValue.first?.id
            }
        }
    }

    private var sidebar: some View {
        List(selection: $selectedAcapellaID) {
            Section {
                ControlPanel(
                    library: library,
                    pickAcapellaFolder: { presentFolderPicker(for: .acapella) },
                    pickInstrumentalFolder: { presentFolderPicker(for: .instrumental) },
                    openLocBrowser: { activeSheet = .loc },
                    openArchiveBrowser: { activeSheet = .archive }
                )
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }

            Section(header: Text("Acapellas (\(library.acapellas.count))")) {
                if library.acapellas.isEmpty {
                    Text("No acapellas yet. Use the buttons above to import a folder or load mock data.")
                        .foregroundStyle(.secondary)
                        .padding(.vertical, 16)
                } else {
                    ForEach(library.acapellas) { track in
                        TrackRow(track: track)
                            .tag(track.id)
                            .contextMenu {
                                RevealButton(url: track.url)
                            }
                    }
                }
            }
        }
        .listStyle(.sidebar)
#if !canImport(AppKit)
        .fileImporter(
            isPresented: $pickAcapellaFolder,
            allowedContentTypes: [.folder],
            allowsMultipleSelection: false,
            onCompletion: { result in
                if case .success(let urls) = result {
                    handleFolderImportResult(urls.first, type: .acapella)
                } else if case .failure(let error) = result {
                    importerError = error.localizedDescription
                }
            }
        )
        .fileImporter(
            isPresented: $pickInstrumentalFolder,
            allowedContentTypes: [.folder],
            allowsMultipleSelection: false,
            onCompletion: { result in
                if case .success(let urls) = result {
                    handleFolderImportResult(urls.first, type: .instrumental)
                } else if case .failure(let error) = result {
                    importerError = error.localizedDescription
                }
            }
        )
#endif
    }

    private enum AuxiliarySheet: Identifiable {
        case loc
        case archive

        var id: String {
            switch self {
            case .loc: return "loc"
            case .archive: return "archive"
            }
        }
    }

    private func handleFolderImportResult(_ url: URL?, type: TrackType) {
        guard let url else { return }
        library.importFolder(at: url, type: type)
    }

    private func presentFolderPicker(for type: TrackType) {
#if canImport(AppKit)
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Choose"
        panel.begin { response in
            if response == .OK {
                handleFolderImportResult(panel.url, type: type)
            }
        }
#else
        switch type {
        case .acapella:
            pickAcapellaFolder = true
        case .instrumental:
            pickInstrumentalFolder = true
        }
#endif
    }

    @ViewBuilder
    private var detailView: some View {
        if let selected = library.track(with: selectedAcapellaID) {
            TrackDetailView(track: selected, matches: library.matches(for: selected))
        } else {
            VStack(alignment: .leading, spacing: 12) {
                Text("Select an acapella")
                    .font(.title)
                Text("Matches will appear here once you import both folders. This beta build infers BPM and key from filenames; scraping and audio analysis will come later.")
                    .foregroundStyle(.secondary)
            }
            .padding()
        }
    }
}

private struct ControlPanel: View {
    @ObservedObject var library: TrackLibrary
    var pickAcapellaFolder: () -> Void
    var pickInstrumentalFolder: () -> Void
    var openLocBrowser: () -> Void
    var openArchiveBrowser: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Library")
                .font(.headline)

            FolderPickerRow(
                title: "Acapellas",
                selectionLabel: library.acapellaFolderLabel,
                action: pickAcapellaFolder
            )

            FolderPickerRow(
                title: "Instrumentals",
                selectionLabel: library.instrumentalFolderLabel,
                action: pickInstrumentalFolder
            )

            Button("Load Mock Data") {
                library.loadMockData()
            }

            Button {
                openLocBrowser()
            } label: {
                Label("Browse Library of Congress", systemImage: "books.vertical")
            }

            Button {
                openArchiveBrowser()
            } label: {
                Label("Browse archive.org", systemImage: "waveform.and.mic")
            }

            if library.isBusy {
                ProgressView()
            }

            Text(library.statusMessage)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding()
        .background(RoundedRectangle(cornerRadius: 10).fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(Color.primary.opacity(0.1))
        )
        .padding(.vertical, 4)
    }
}

private struct TrackRow: View {
    let track: Track

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(track.title)
                .font(.headline)
                .lineLimit(1)
            if let artist = track.artist {
                Text(artist)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: 8) {
                if let bpm = track.bpm {
                    Tag(text: "\(Int(round(bpm))) BPM")
                }
                if let key = track.key {
                    Tag(text: "\(key.displayName) \(key.camelotCode ?? "")")
                }
            }
        }
        .padding(.vertical, 8)
    }
}

private struct TrackDetailView: View {
    let track: Track
    let matches: [TrackMatch]
    @StateObject private var mixController = MixPlaybackController()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                MixPlaybackPanel(controller: mixController)
                    .onDisappear {
                        mixController.stop()
                    }
                    .onChange(of: track.id) { _ in
                        mixController.stop()
                    }
                Divider()
                if matches.isEmpty {
                    Text("No compatible instrumentals yet. Try importing folders with clearer BPM/key names (e.g., “Song Name 124BPM 8A”).")
                        .foregroundStyle(.secondary)
                        .padding(.top, 16)
                } else {
                    ForEach(matches) { match in
                        MatchRow(match: match, track: track, mixController: mixController)
                            .padding()
                            .background(
                                RoundedRectangle(cornerRadius: 10)
                                    .fill(Color(nsColor: .underPageBackgroundColor))
                            )
                    }
                }
            }
            .padding()
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(track.title)
                .font(.title2.bold())
            if let artist = track.artist {
                Text(artist)
                    .font(.headline)
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: 8) {
                if let bpm = track.bpm {
                    Tag(text: "\(String(format: "%.1f", bpm)) BPM")
                } else {
                    Tag(text: "BPM Unknown")
                        .foregroundColor(.secondary)
                }
                if let key = track.key {
                    Tag(text: key.displayName + (key.camelotCode.map { " (\($0))" } ?? ""))
                } else {
                    Tag(text: "Key Unknown")
                        .foregroundColor(.secondary)
                }
            }
        }
    }
}

private struct MixPlaybackPanel: View {
    @ObservedObject var controller: MixPlaybackController
    @State private var vocalScrubValue: Double = 0
    @State private var instrumentalScrubValue: Double = 0
    @State private var isVocalScrubbing = false
    @State private var isInstrumentalScrubbing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Mix Preview")
                    .font(.headline)
                Spacer()
                if controller.isLoading {
                    ProgressView()
                }
                if controller.isPlaying {
                    Button {
                        controller.stop()
                    } label: {
                        Label("Stop", systemImage: "stop.fill")
                    }
                    .buttonStyle(.bordered)
                }
            }

            Text(controller.statusMessage)
                .font(.subheadline)
            if !controller.adjustmentSummary.isEmpty {
                Text(controller.adjustmentSummary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Divider()

            HStack(alignment: .top, spacing: 24) {
                trackControls(
                    title: "Acapella",
                    trackType: .acapella,
                    duration: controller.acapellaDuration,
                    progress: $vocalScrubValue,
                    isScrubbing: $isVocalScrubbing,
                    gain: Binding(
                        get: { Double(controller.acapellaGain) },
                        set: { controller.acapellaGain = Float($0) }
                    ),
                    pitch: Binding(
                        get: { controller.acapellaPitchPercent },
                        set: { controller.acapellaPitchPercent = $0 }
                    ),
                    muteBinding: $controller.isVocalMuted,
                    isTapMuted: controller.isVocalTapMuted,
                    tapHandler: { controller.setTapMute(for: .acapella, active: $0) }
                )

                trackControls(
                    title: "Instrumental",
                    trackType: .instrumental,
                    duration: controller.instrumentalDuration,
                    progress: $instrumentalScrubValue,
                    isScrubbing: $isInstrumentalScrubbing,
                    gain: Binding(
                        get: { Double(controller.instrumentalGain) },
                        set: { controller.instrumentalGain = Float($0) }
                    ),
                    pitch: Binding(
                        get: { controller.instrumentalPitchPercent },
                        set: { controller.instrumentalPitchPercent = $0 }
                    ),
                    muteBinding: $controller.isInstrumentalMuted,
                    isTapMuted: controller.isInstrumentalTapMuted,
                    tapHandler: { controller.setTapMute(for: .instrumental, active: $0) }
                )
            }
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(Color(nsColor: .underPageBackgroundColor))
        )
        .onAppear {
            vocalScrubValue = controller.acapellaProgress
            instrumentalScrubValue = controller.instrumentalProgress
        }
        .onChange(of: controller.acapellaProgress) { newValue in
            if !isVocalScrubbing {
                vocalScrubValue = newValue
            }
        }
        .onChange(of: controller.instrumentalProgress) { newValue in
            if !isInstrumentalScrubbing {
                instrumentalScrubValue = newValue
            }
        }
    }

    @ViewBuilder
    private func trackControls(
        title: String,
        trackType: TrackType,
        duration: TimeInterval,
        progress: Binding<Double>,
        isScrubbing: Binding<Bool>,
        gain: Binding<Double>,
        pitch: Binding<Double>,
        muteBinding: Binding<Bool>,
        isTapMuted: Bool,
        tapHandler: @escaping (Bool) -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.subheadline.bold())

            Slider(
                value: progress,
                in: 0...1,
                onEditingChanged: { editing in
                    isScrubbing.wrappedValue = editing
                    if !editing {
                        controller.scrub(track: trackType, to: progress.wrappedValue)
                    }
                }
            )
            .disabled(duration <= 0 || !controller.isPlaying)

            HStack {
                Text(formattedTime(duration * progress.wrappedValue))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Text(formattedTime(duration))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("Gain \(String(format: "%.1fx", gain.wrappedValue))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Slider(value: gain, in: 0...2, step: 0.01)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("Pitch \(formattedPercent(pitch.wrappedValue))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Slider(value: pitch, in: -10...10, step: 0.1)
            }

            Toggle("Mute", isOn: muteBinding)
                .toggleStyle(.switch)

            MomentaryMuteButton(
                label: "Tap Mute",
                isActive: isTapMuted,
                onPress: { tapHandler(true) },
                onRelease: { tapHandler(false) }
            )
            .disabled(!controller.isPlaying)
        }
    }

    private func formattedTime(_ seconds: TimeInterval) -> String {
        guard seconds.isFinite else { return "0:00" }
        let clamped = max(0, Int(seconds.rounded()))
        let minutes = clamped / 60
        let secs = clamped % 60
        return String(format: "%d:%02d", minutes, secs)
    }
    private func formattedPercent(_ value: Double) -> String {
        let sign = value > 0 ? "+" : ""
        return "\(sign)\(String(format: "%.1f", value))%"
    }
}

private struct MatchRow: View {
    let match: TrackMatch
    let track: Track
    @ObservedObject var mixController: MixPlaybackController

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading) {
                    Text(match.instrumental.title)
                        .font(.headline)
                        .lineLimit(1)
                    if let artist = match.instrumental.artist {
                        Text(artist)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                HStack(spacing: 8) {
                    Button {
                        if mixController.activeMatchID == match.id, mixController.isPlaying {
                            mixController.stop()
                        } else {
                            mixController.preview(acapella: track, match: match)
                        }
                    } label: {
                        Label(
                            mixController.activeMatchID == match.id && mixController.isPlaying ? "Stop" : "Preview Mix",
                            systemImage: mixController.activeMatchID == match.id && mixController.isPlaying ? "stop.circle" : "play.circle"
                        )
                    }
                    .buttonStyle(.borderedProminent)

                    RevealButton(url: match.instrumental.url)
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 4) {
                Text("BPM: \(match.bpmCompatibility.summary)")
                    .font(.subheadline)
                Text("Key: \(keySummary)")
                    .font(.subheadline)
            }

            if mixController.activeMatchID == match.id {
                Text(mixController.adjustmentSummary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var keySummary: String {
        if let key = match.instrumental.key {
            let camelot = key.camelotCode.map { " (\($0))" } ?? ""
            return "\(match.keyCompatibility.rawValue) – \(key.displayName)\(camelot)"
        }
        return "\(match.keyCompatibility.rawValue) – Unknown key"
    }
}

private struct FolderPickerRow: View {
    let title: String
    let selectionLabel: String
    let action: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.subheadline)
            HStack {
                Button(action: action) {
                    Label("Choose Folder", systemImage: "folder")
                }
                Spacer()
                Text(selectionLabel)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
    }
}

private struct Tag: View {
    var text: String

    var body: some View {
        Text(text)
            .font(.caption)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(
                Capsule()
                    .fill(Color.primary.opacity(0.08))
            )
    }
}

private struct RevealButton: View {
    let url: URL

    var body: some View {
        Button {
            revealInFinder(url: url)
        } label: {
            Label("Show in Finder", systemImage: "magnifyingglass")
        }
        .buttonStyle(.plain)
    }
}

private struct MomentaryMuteButton: View {
    let label: String
    let isActive: Bool
    let onPress: () -> Void
    let onRelease: () -> Void

    @State private var isPressed = false

    var body: some View {
        Text(label)
            .font(.caption)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill((isActive || isPressed) ? Color.red.opacity(0.8) : Color.primary.opacity(0.15))
            )
            .foregroundStyle(isActive || isPressed ? .white : .primary)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        if !isPressed {
                            isPressed = true
                            onPress()
                        }
                    }
                    .onEnded { _ in
                        isPressed = false
                        onRelease()
                    }
            )
    }
}

private func revealInFinder(url: URL) {
#if canImport(AppKit)
    NSWorkspace.shared.activateFileViewerSelecting([url])
#endif
}
