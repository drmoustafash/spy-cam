import SwiftUI

@main
struct BackgroundRecorderApp: App {
    @StateObject private var appState = AppState()
    @StateObject private var camera = CameraManager()
    @StateObject private var store = RecordingStore()

    init() {
        Prefs.registerDefaults()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(appState)
                .environmentObject(camera)
                .environmentObject(store)
                .preferredColorScheme(.dark)
        }
    }
}

final class AppState: ObservableObject {
    enum Phase { case splash, locked, main }

    @Published var phase: Phase = .splash

    var needsLock: Bool { Prefs.passcodeEnabled && PasscodeManager.hasPasscode }

    func finishSplash() {
        phase = needsLock ? .locked : .main
    }

    func lockIfNeeded() {
        if phase == .main && needsLock { phase = .locked }
    }

    func unlock() {
        phase = .main
    }
}
