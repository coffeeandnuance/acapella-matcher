import SwiftUI
#if canImport(AppKit)
import AppKit
#endif

@main
struct AcapellaMatcherApp: App {
#if canImport(AppKit)
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
#endif
    @StateObject private var library = TrackLibrary()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(library)
        }
        .windowStyle(.automatic)
    }
}
