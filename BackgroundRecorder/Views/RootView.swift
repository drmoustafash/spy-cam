import SwiftUI

struct RootView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var camera: CameraManager
    @EnvironmentObject private var store: RecordingStore
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(Prefs.Key.privacyScreen) private var privacyScreen = true

    var body: some View {
        ZStack {
            switch appState.phase {
            case .splash:
                SplashView().transition(.opacity)
            case .locked:
                LockView().transition(.opacity)
            case .main:
                MainTabView().transition(.opacity)
            }

            if camera.blackScreenActive && appState.phase == .main {
                BlackScreenView()
                    .transition(.opacity)
                    .zIndex(10)
            }

            if privacyScreen && scenePhase != .active && !camera.blackScreenActive && appState.phase != .splash {
                PrivacyCover().zIndex(20)
            }
        }
        .animation(.easeInOut(duration: 0.35), value: appState.phase)
        .animation(.easeInOut(duration: 0.25), value: camera.blackScreenActive)
        .onAppear(perform: wireUp)
        .onChange(of: scenePhase) { phase in
            switch phase {
            case .background:
                camera.handleEnterBackground()
                appState.lockIfNeeded()
            case .active:
                camera.resumeIfNeeded()
            default:
                break
            }
        }
        .onChange(of: appState.phase) { phase in
            if phase == .main { camera.resumeIfNeeded() }
        }
    }

    private func wireUp() {
        let store = self.store
        let appState = self.appState
        camera.onRecordingSaved = { url in
            store.reload()
            if Prefs.autoSaveToPhotos {
                Task { try? await RecordingStore.saveToPhotos(url) }
            }
        }
        camera.canAutoResume = { appState.phase == .main }
    }
}

struct MainTabView: View {
    @State private var tab = 0

    var body: some View {
        TabView(selection: $tab) {
            RecorderView()
                .tabItem { Label("Record", systemImage: "record.circle") }
                .tag(0)
            LibraryView()
                .tabItem { Label("Videos", systemImage: "play.rectangle.on.rectangle") }
                .tag(1)
            SettingsView()
                .tabItem { Label("Settings", systemImage: "gearshape.fill") }
                .tag(2)
        }
        .tint(Theme.gold)
    }
}
