import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var camera: CameraManager
    @EnvironmentObject private var store: RecordingStore

    // Camera
    @AppStorage(Prefs.Key.camera) private var cameraSide: CameraSide = .back
    @AppStorage(Prefs.Key.quality) private var quality: VideoQuality = .hd1080
    @AppStorage(Prefs.Key.frameRate) private var frameRate = 30
    @AppStorage(Prefs.Key.recordAudio) private var recordAudio = true
    @AppStorage(Prefs.Key.stabilization) private var stabilization = true
    @AppStorage(Prefs.Key.hevc) private var hevc = true
    // Recording
    @AppStorage(Prefs.Key.maxDuration) private var maxDuration = 0
    @AppStorage(Prefs.Key.startDelay) private var startDelay = 0
    @AppStorage(Prefs.Key.autoResume) private var autoResume = true
    @AppStorage(Prefs.Key.autoSaveToPhotos) private var autoSaveToPhotos = false
    @AppStorage(Prefs.Key.volumeButton) private var volumeButtons = true
    @AppStorage(Prefs.Key.haptics) private var haptics = true
    // Black screen
    @AppStorage(Prefs.Key.blackScreenOnRecord) private var blackScreenOnRecord = false
    @AppStorage(Prefs.Key.dimBrightness) private var dimBrightness = true
    @AppStorage(Prefs.Key.showTimerOnBlack) private var showTimerOnBlack = false
    @AppStorage(Prefs.Key.showPreview) private var showPreview = true
    // Security
    @AppStorage(Prefs.Key.passcodeEnabled) private var passcodeEnabled = false
    @AppStorage(Prefs.Key.biometrics) private var biometrics = true
    @AppStorage(Prefs.Key.privacyScreen) private var privacyScreen = true

    @State private var showPasscodeSetup = false
    @State private var showDeleteAll = false

    var body: some View {
        NavigationStack {
            Form {
                cameraSection
                recordingSection
                blackScreenSection
                securitySection
                storageSection
                Section("About") {
                    LabeledContent("App", value: AppInfo.name)
                    LabeledContent("Version", value: Bundle.main.appVersion)
                }
            }
            .navigationTitle("Settings")
            .onChange(of: cameraSide) { _ in camera.reconfigure() }
            .onChange(of: quality) { _ in camera.reconfigure() }
            .onChange(of: frameRate) { _ in camera.reconfigure() }
            .onChange(of: recordAudio) { _ in camera.reconfigure() }
            .onChange(of: stabilization) { _ in camera.reconfigure() }
            .onChange(of: hevc) { _ in camera.reconfigure() }
            .sheet(isPresented: $showPasscodeSetup) {
                PasscodeSetupView { success in
                    if success { passcodeEnabled = true }
                }
            }
            .confirmationDialog("Delete all \(store.recordings.count) videos?",
                                isPresented: $showDeleteAll, titleVisibility: .visible) {
                Button("Delete All", role: .destructive) { store.deleteAll() }
            } message: {
                Text("This can't be undone.")
            }
        }
    }

    private var cameraSection: some View {
        Section {
            Picker("Camera", selection: $cameraSide) {
                ForEach(CameraSide.allCases) { Text($0.title).tag($0) }
            }
            Picker("Resolution", selection: $quality) {
                ForEach(VideoQuality.allCases) { Text($0.title).tag($0) }
            }
            Picker("Frame Rate", selection: $frameRate) {
                Text("30 fps").tag(30)
                Text("60 fps").tag(60)
            }
            Toggle("Record Sound", isOn: $recordAudio)
            Toggle("Video Stabilization", isOn: $stabilization)
            Toggle("High Efficiency (HEVC)", isOn: $hevc)
        } header: {
            Text("Camera")
        } footer: {
            Text(camera.isRecording
                 ? "Stop recording to change camera settings."
                 : "HEVC makes files about half the size. Turn it off for the widest compatibility.")
        }
        .disabled(camera.isRecording)
    }

    private var recordingSection: some View {
        Section {
            Picker("Stop Automatically After", selection: $maxDuration) {
                ForEach(Prefs.maxDurationOptions, id: \.self) { minutes in
                    Text(minutes == 0 ? "Never" : "\(minutes) min").tag(minutes)
                }
            }
            Picker("Start Delay", selection: $startDelay) {
                ForEach(Prefs.startDelayOptions, id: \.self) { seconds in
                    Text(seconds == 0 ? "None" : "\(seconds) sec").tag(seconds)
                }
            }
            Toggle("Resume After Interruptions", isOn: $autoResume)
            Toggle("Save Copies to Photos", isOn: $autoSaveToPhotos)
            Toggle("Volume Buttons Start/Stop", isOn: $volumeButtons)
            Toggle("Vibrate on Start/Stop", isOn: $haptics)
        } header: {
            Text("Recording")
        } footer: {
            Text("iOS pauses the camera whenever this app leaves the screen or the phone locks. Use Black Screen mode to keep recording with the screen dark. With “Resume After Interruptions” on, a new clip starts automatically when you come back.")
        }
    }

    private var blackScreenSection: some View {
        Section {
            Toggle("Black Screen When Recording Starts", isOn: $blackScreenOnRecord)
            Toggle("Lower Brightness", isOn: $dimBrightness)
            Toggle("Show Faint Timer", isOn: $showTimerOnBlack)
            Toggle("Show Camera Preview", isOn: $showPreview)
        } header: {
            Text("Black Screen")
        } footer: {
            Text("Long-press the black screen to exit. Double-tap it to start or stop recording.")
        }
    }

    private var securitySection: some View {
        Section {
            Toggle("Passcode Lock", isOn: Binding(
                get: { passcodeEnabled },
                set: { newValue in
                    if newValue {
                        showPasscodeSetup = true
                    } else {
                        PasscodeManager.removePasscode()
                        passcodeEnabled = false
                    }
                }
            ))
            if passcodeEnabled {
                if PasscodeManager.biometricSymbol != nil {
                    Toggle("Unlock with \(PasscodeManager.biometricName)", isOn: $biometrics)
                }
                Button("Change Passcode") { showPasscodeSetup = true }
            }
            Toggle("Hide in App Switcher", isOn: $privacyScreen)
        } header: {
            Text("Privacy & Security")
        } footer: {
            Text("The passcode is asked for every time you open the app.")
        }
    }

    private var storageSection: some View {
        Section("Storage") {
            LabeledContent("Videos", value: "\(store.recordings.count)")
            LabeledContent("Space Used", value: Format.bytes(store.totalSize))
            LabeledContent("Free on iPhone", value: RecordingStore.freeSpace.map(Format.bytes) ?? "—")
            Button("Delete All Videos", role: .destructive) { showDeleteAll = true }
                .disabled(store.recordings.isEmpty)
        }
    }
}
