import AVFoundation
import UIKit

/// Owns the capture session and the movie file output.
///
/// All AVFoundation work happens on `sessionQueue`; published state is
/// only changed on the main thread.
final class CameraManager: NSObject, ObservableObject {
    enum AuthState { case unknown, authorized, denied }

    @Published private(set) var authorization: AuthState = .unknown
    @Published private(set) var isRecording = false
    @Published private(set) var elapsed: TimeInterval = 0
    @Published private(set) var countdown: Int?
    @Published private(set) var torchOn = false
    @Published private(set) var hasTorch = false
    @Published private(set) var zoomFactor: CGFloat = 1
    @Published private(set) var maxZoom: CGFloat = 1
    @Published var blackScreenActive = false
    @Published var errorMessage: String?

    let session = AVCaptureSession()

    /// Called on the main thread with the URL of every successfully saved recording.
    var onRecordingSaved: ((URL) -> Void)?
    /// Asked before recording resumes on its own (e.g. false while the passcode screen is up).
    var canAutoResume: () -> Bool = { true }

    private let sessionQueue = DispatchQueue(label: "recorder.session")
    private let movieOutput = AVCaptureMovieFileOutput()
    private var videoInput: AVCaptureDeviceInput?
    private var audioInput: AVCaptureDeviceInput?
    private var rotationCoordinator: AnyObject?
    private var clockTimer: Timer?
    private var countdownTimer: Timer?
    private var recordingStart: Date?
    private var finalizeTask: UIBackgroundTaskIdentifier = .invalid
    private var resumePending = false
    private var reconfigureScheduled = false

    override init() {
        super.init()
        session.automaticallyConfiguresApplicationAudioSession = false
        let nc = NotificationCenter.default
        nc.addObserver(self, selector: #selector(sessionWasInterrupted(_:)),
                       name: AVCaptureSession.wasInterruptedNotification, object: session)
        nc.addObserver(self, selector: #selector(sessionInterruptionEnded(_:)),
                       name: AVCaptureSession.interruptionEndedNotification, object: session)
        nc.addObserver(self, selector: #selector(sessionRuntimeError(_:)),
                       name: AVCaptureSession.runtimeErrorNotification, object: session)
        nc.addObserver(self, selector: #selector(subjectAreaChanged(_:)),
                       name: AVCaptureDevice.subjectAreaDidChangeNotification, object: nil)
    }

    // MARK: - Setup

    /// Asks for permissions, then (re)builds and starts the capture session.
    func prepare() async {
        let videoOK = await Self.requestAccess(for: .video)
        if Prefs.recordAudio { _ = await Self.requestAccess(for: .audio) }
        await MainActor.run { self.authorization = videoOK ? .authorized : .denied }
        guard videoOK else { return }

        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            sessionQueue.async {
                self.configureAudioSession()
                self.configureSession()
                if !self.session.isRunning { self.session.startRunning() }
                continuation.resume()
            }
        }
    }

    /// Applies changed settings (camera, quality, frame rate, audio...).
    /// Several settings can change at once, so rebuilds are coalesced.
    func reconfigure() {
        guard !isRecording, !reconfigureScheduled else { return }
        reconfigureScheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            self.reconfigureScheduled = false
            Task { await self.prepare() }
        }
    }

    private static func requestAccess(for type: AVMediaType) async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: type) {
        case .authorized: return true
        case .notDetermined: return await AVCaptureDevice.requestAccess(for: type)
        default: return false
        }
    }

    private func configureAudioSession() {
        let audio = AVAudioSession.sharedInstance()
        // mixWithOthers: recording does not stop music or other audio playing on the phone.
        try? audio.setCategory(.playAndRecord, mode: .videoRecording,
                               options: [.mixWithOthers, .defaultToSpeaker, .allowBluetoothA2DP])
        try? audio.setActive(true)
    }

    private func configureSession() {
        let quality = Prefs.quality
        let fps = Prefs.frameRate
        let side = Prefs.camera
        let wantsAudio = Prefs.recordAudio && AVCaptureDevice.authorizationStatus(for: .audio) == .authorized

        session.beginConfiguration()
        defer { session.commitConfiguration() }

        session.sessionPreset = session.canSetSessionPreset(quality.preset) ? quality.preset : .high

        // Video input
        if let input = videoInput {
            session.removeInput(input)
            videoInput = nil
        }
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: side.position)
                ?? AVCaptureDevice.default(for: .video) else {
            publishError("No camera is available on this device.")
            return
        }
        do {
            let input = try AVCaptureDeviceInput(device: device)
            if session.canAddInput(input) {
                session.addInput(input)
                videoInput = input
            }
        } catch {
            publishError("Could not open the camera: \(error.localizedDescription)")
            return
        }
        configureDevice(device, fps: fps, quality: quality)

        // Audio input
        if wantsAudio {
            if audioInput == nil,
               let mic = AVCaptureDevice.default(for: .audio),
               let input = try? AVCaptureDeviceInput(device: mic),
               session.canAddInput(input) {
                session.addInput(input)
                audioInput = input
            }
        } else if let input = audioInput {
            session.removeInput(input)
            audioInput = nil
        }

        // Output
        if !session.outputs.contains(movieOutput), session.canAddOutput(movieOutput) {
            session.addOutput(movieOutput)
        }
        if let connection = movieOutput.connection(with: .video) {
            if connection.isVideoStabilizationSupported {
                connection.preferredVideoStabilizationMode = Prefs.stabilization ? .auto : .off
            }
            let codec: AVVideoCodecType = (Prefs.hevc && movieOutput.availableVideoCodecTypes.contains(.hevc)) ? .hevc : .h264
            movieOutput.setOutputSettings([AVVideoCodecKey: codec], for: connection)
        }

        // Lets recording continue in Split View / Slide Over on iPad and with
        // Picture in Picture where the system allows it.
        if session.isMultitaskingCameraAccessSupported {
            session.isMultitaskingCameraAccessEnabled = true
        }

        if #available(iOS 17.0, *) {
            rotationCoordinator = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: nil)
        }

        let maxZ = min(device.activeFormat.videoMaxZoomFactor, 10)
        let torch = device.hasTorch
        DispatchQueue.main.async {
            self.maxZoom = maxZ
            self.zoomFactor = 1
            self.hasTorch = torch
            self.torchOn = false
        }
    }

    private func configureDevice(_ device: AVCaptureDevice, fps: Int, quality: VideoQuality) {
        do {
            try device.lockForConfiguration()
            defer { device.unlockForConfiguration() }

            let target = Double(fps)
            if fps > 30 {
                // High frame rates need an explicit format; presets only give 30 fps.
                let (w, h) = quality.dimensions
                let match = device.formats.first { format in
                    let dims = CMVideoFormatDescriptionGetDimensions(format.formatDescription)
                    return dims.width == w && dims.height == h
                        && format.videoSupportedFrameRateRanges.contains { $0.maxFrameRate >= target }
                }
                if let match { device.activeFormat = match }
            }
            let supported = device.activeFormat.videoSupportedFrameRateRanges.contains {
                $0.minFrameRate <= target && $0.maxFrameRate >= target
            }
            if supported {
                let frame = CMTime(value: 1, timescale: CMTimeScale(fps))
                device.activeVideoMinFrameDuration = frame
                device.activeVideoMaxFrameDuration = frame
            }
            if device.isFocusModeSupported(.continuousAutoFocus) { device.focusMode = .continuousAutoFocus }
            if device.isExposureModeSupported(.continuousAutoExposure) { device.exposureMode = .continuousAutoExposure }
            if device.isLowLightBoostSupported { device.automaticallyEnablesLowLightBoostWhenAvailable = true }
        } catch {
            // Keep the device's defaults if it can't be locked.
        }
    }

    // MARK: - Recording

    func toggleRecording() {
        if isRecording {
            stopRecording()
        } else if countdown != nil {
            cancelCountdown()
        } else {
            beginRecording()
        }
    }

    /// Starts recording, after the countdown if a start delay is set.
    func beginRecording() {
        guard authorization == .authorized, !isRecording, countdown == nil else { return }
        let delay = Prefs.startDelay
        guard delay > 0 else {
            startRecording()
            return
        }
        countdown = delay
        Haptics.tick()
        countdownTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] timer in
            guard let self else { timer.invalidate(); return }
            let next = (self.countdown ?? 1) - 1
            if next <= 0 {
                timer.invalidate()
                self.countdownTimer = nil
                self.countdown = nil
                self.startRecording()
            } else {
                self.countdown = next
                Haptics.tick()
            }
        }
    }

    func cancelCountdown() {
        countdownTimer?.invalidate()
        countdownTimer = nil
        countdown = nil
    }

    private func startRecording() {
        guard authorization == .authorized, !movieOutput.isRecording else { return }
        if let free = RecordingStore.freeSpace, free < 200_000_000 {
            errorMessage = "Your iPhone is almost out of storage. Free up space to record."
            Haptics.error()
            return
        }
        let url = RecordingStore.makeNewRecordingURL()
        let minutes = Prefs.maxDurationMinutes
        sessionQueue.async {
            if !self.session.isRunning { self.session.startRunning() }
            if let connection = self.movieOutput.connection(with: .video) {
                self.applyRotation(connection)
            }
            self.movieOutput.maxRecordedDuration = minutes > 0
                ? CMTime(seconds: Double(minutes * 60), preferredTimescale: 600)
                : .invalid
            self.movieOutput.startRecording(to: url, recordingDelegate: self)
        }
        // If the phone auto-locks, iOS stops the camera, so keep the screen awake.
        UIApplication.shared.isIdleTimerDisabled = true
        if Prefs.blackScreenOnRecord { blackScreenActive = true }
        Haptics.start()
    }

    func stopRecording() {
        resumePending = false
        sessionQueue.async {
            if self.movieOutput.isRecording { self.movieOutput.stopRecording() }
        }
    }

    /// Records in the orientation the phone is held, even though the UI is portrait-only.
    private func applyRotation(_ connection: AVCaptureConnection) {
        if #available(iOS 17.0, *) {
            var angle: CGFloat = 90
            if let coordinator = rotationCoordinator as? AVCaptureDevice.RotationCoordinator {
                angle = coordinator.videoRotationAngleForHorizonLevelCapture
            }
            if connection.isVideoRotationAngleSupported(angle) {
                connection.videoRotationAngle = angle
            }
        } else if connection.isVideoOrientationSupported {
            connection.videoOrientation = .portrait
        }
    }

    // MARK: - App lifecycle

    /// iOS stops the camera when the app leaves the screen. The file being
    /// written is finished and kept; this asks for time to finish writing it.
    func handleEnterBackground() {
        cancelCountdown()
        Brightness.restore()
        blackScreenActive = false
        guard isRecording else { return }
        beginFinalizeTask()
        stopRecording()
        resumePending = Prefs.autoResume
    }

    /// Starts a new recording if one was cut short by the app leaving the screen.
    func resumeIfNeeded() {
        guard resumePending, canAutoResume() else { return }
        resumePending = false
        sessionQueue.async {
            if !self.session.isRunning { self.session.startRunning() }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            if !self.isRecording { self.startRecording() }
        }
    }

    private func beginFinalizeTask() {
        guard finalizeTask == .invalid else { return }
        finalizeTask = UIApplication.shared.beginBackgroundTask(withName: "FinishRecording") { [weak self] in
            self?.endFinalizeTask()
        }
    }

    private func endFinalizeTask() {
        guard finalizeTask != .invalid else { return }
        UIApplication.shared.endBackgroundTask(finalizeTask)
        finalizeTask = .invalid
    }

    // MARK: - Camera controls

    func switchCamera() {
        guard !isRecording else { return }
        let next: CameraSide = Prefs.camera == .back ? .front : .back
        UserDefaults.standard.set(next.rawValue, forKey: Prefs.Key.camera)
        reconfigure()
    }

    func toggleTorch() {
        sessionQueue.async {
            guard let device = self.videoInput?.device, device.hasTorch else { return }
            do {
                try device.lockForConfiguration()
                let on = device.torchMode != .on
                device.torchMode = on ? .on : .off
                device.unlockForConfiguration()
                DispatchQueue.main.async { self.torchOn = on }
            } catch {}
        }
    }

    func setZoom(_ factor: CGFloat) {
        let clamped = max(1, min(factor, maxZoom))
        zoomFactor = clamped
        sessionQueue.async {
            guard let device = self.videoInput?.device else { return }
            do {
                try device.lockForConfiguration()
                device.videoZoomFactor = clamped
                device.unlockForConfiguration()
            } catch {}
        }
    }

    /// `devicePoint` is in the capture device's 0...1 coordinate space.
    func focus(at devicePoint: CGPoint) {
        sessionQueue.async {
            guard let device = self.videoInput?.device else { return }
            do {
                try device.lockForConfiguration()
                if device.isFocusPointOfInterestSupported, device.isFocusModeSupported(.autoFocus) {
                    device.focusPointOfInterest = devicePoint
                    device.focusMode = .autoFocus
                }
                if device.isExposurePointOfInterestSupported, device.isExposureModeSupported(.autoExpose) {
                    device.exposurePointOfInterest = devicePoint
                    device.exposureMode = .autoExpose
                }
                device.isSubjectAreaChangeMonitoringEnabled = true
                device.unlockForConfiguration()
            } catch {}
        }
    }

    // MARK: - Notifications

    @objc private func subjectAreaChanged(_ note: Notification) {
        // After a tap-to-focus, go back to continuous focus when the scene changes.
        sessionQueue.async {
            guard let device = self.videoInput?.device else { return }
            do {
                try device.lockForConfiguration()
                if device.isFocusModeSupported(.continuousAutoFocus) {
                    device.focusPointOfInterest = CGPoint(x: 0.5, y: 0.5)
                    device.focusMode = .continuousAutoFocus
                }
                if device.isExposureModeSupported(.continuousAutoExposure) {
                    device.exposureMode = .continuousAutoExposure
                }
                device.isSubjectAreaChangeMonitoringEnabled = false
                device.unlockForConfiguration()
            } catch {}
        }
    }

    @objc private func sessionWasInterrupted(_ note: Notification) {
        DispatchQueue.main.async {
            // e.g. a phone call or another app took the camera.
            if self.isRecording && Prefs.autoResume { self.resumePending = true }
        }
    }

    @objc private func sessionInterruptionEnded(_ note: Notification) {
        DispatchQueue.main.async {
            if UIApplication.shared.applicationState == .active { self.resumeIfNeeded() }
        }
    }

    @objc private func sessionRuntimeError(_ note: Notification) {
        guard let error = note.userInfo?[AVCaptureSessionErrorKey] as? AVError else { return }
        if error.code == .mediaServicesWereReset {
            sessionQueue.async {
                if !self.session.isRunning { self.session.startRunning() }
            }
        } else {
            publishError("Camera error: \(error.localizedDescription)")
        }
    }

    private func publishError(_ message: String) {
        DispatchQueue.main.async { self.errorMessage = message }
    }
}

// MARK: - AVCaptureFileOutputRecordingDelegate

extension CameraManager: AVCaptureFileOutputRecordingDelegate {
    func fileOutput(_ output: AVCaptureFileOutput, didStartRecordingTo fileURL: URL,
                    from connections: [AVCaptureConnection]) {
        DispatchQueue.main.async {
            self.isRecording = true
            let start = Date()
            self.recordingStart = start
            self.elapsed = 0
            self.clockTimer?.invalidate()
            self.clockTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
                guard let self, let begin = self.recordingStart else { return }
                self.elapsed = Date().timeIntervalSince(begin)
            }
        }
    }

    func fileOutput(_ output: AVCaptureFileOutput, didFinishRecordingTo outputFileURL: URL,
                    from connections: [AVCaptureConnection], error: Error?) {
        // Interruptions, the duration limit and low disk space all end with an
        // "error" even though the file is complete and playable.
        var success = true
        if let nsError = error as NSError? {
            success = (nsError.userInfo[AVErrorRecordingSuccessfullyFinishedKey] as? Bool) ?? false
        }
        DispatchQueue.main.async {
            self.clockTimer?.invalidate()
            self.clockTimer = nil
            self.isRecording = false
            self.recordingStart = nil
            if !self.blackScreenActive { UIApplication.shared.isIdleTimerDisabled = false }
            if success {
                self.onRecordingSaved?(outputFileURL)
                Haptics.stop()
            } else {
                try? FileManager.default.removeItem(at: outputFileURL)
                self.errorMessage = "The recording could not be saved. \(error?.localizedDescription ?? "")"
                Haptics.error()
            }
            self.endFinalizeTask()
        }
    }
}
