import SwiftUI
import UIKit

struct RecorderView: View {
    @EnvironmentObject private var camera: CameraManager
    @AppStorage(Prefs.Key.showPreview) private var showPreview = true
    @AppStorage(Prefs.Key.volumeButton) private var volumeButtons = true
    @AppStorage(Prefs.Key.quality) private var quality: VideoQuality = .hd1080
    @AppStorage(Prefs.Key.frameRate) private var frameRate = 30
    @AppStorage(Prefs.Key.maxDuration) private var maxDuration = 0

    @State private var pinchStartZoom: CGFloat = 1
    @State private var focusPoint: CGPoint?
    @State private var focusToken = 0
    @State private var blink = false
    @State private var freeSpace: Int64?

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if camera.authorization == .denied {
                PermissionDeniedView()
            } else {
                preview
            }

            VStack(spacing: 0) {
                topBar
                HStack {
                    Spacer()
                    sideButtons
                }
                .padding(.top, 14)
                Spacer()
                if let count = camera.countdown {
                    Text("\(count)")
                        .font(.system(size: 120, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.6), radius: 10)
                        .transition(.scale.combined(with: .opacity))
                        .id(count)
                    Spacer()
                }
                bottomControls
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 12)
        }
        .animation(.easeInOut(duration: 0.2), value: camera.countdown)
        .onAppear {
            freeSpace = RecordingStore.freeSpace
            withAnimation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true)) { blink = true }
        }
        .onChange(of: camera.isRecording) { _ in freeSpace = RecordingStore.freeSpace }
        .alert("Recorder", isPresented: Binding(
            get: { camera.errorMessage != nil },
            set: { if !$0 { camera.errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(camera.errorMessage ?? "")
        }
    }

    // MARK: - Preview

    private var preview: some View {
        CameraPreview(
            session: camera.session,
            volumeButtonsEnabled: volumeButtons,
            onFocus: { devicePoint, viewPoint in
                camera.focus(at: devicePoint)
                showFocus(at: viewPoint)
            },
            onPinch: { state, scale in
                switch state {
                case .began: pinchStartZoom = camera.zoomFactor
                case .changed: camera.setZoom(pinchStartZoom * scale)
                default: break
                }
            },
            onHardwareButton: { camera.toggleRecording() }
        )
        .overlay {
            if !showPreview {
                ZStack {
                    Theme.background
                    VStack(spacing: 10) {
                        Image(systemName: "eye.slash.fill").font(.system(size: 34))
                        Text("Preview hidden").font(.headline)
                        Text(camera.isRecording ? "Recording continues normally" : "The camera is still active")
                            .font(.subheadline)
                    }
                    .foregroundStyle(.white.opacity(0.5))
                }
                .allowsHitTesting(false)
            }
        }
        .overlay {
            if let point = focusPoint, showPreview {
                RoundedRectangle(cornerRadius: 6)
                    .stroke(Theme.gold, lineWidth: 1.5)
                    .frame(width: 76, height: 76)
                    .position(point)
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }
        }
        .ignoresSafeArea()
    }

    private func showFocus(at point: CGPoint) {
        focusToken += 1
        let token = focusToken
        withAnimation(.easeOut(duration: 0.15)) { focusPoint = point }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            if token == focusToken { withAnimation { focusPoint = nil } }
        }
    }

    // MARK: - Top

    private var topBar: some View {
        HStack {
            HStack(spacing: 8) {
                Circle()
                    .fill(camera.isRecording ? Theme.recordRed : Color.gray)
                    .frame(width: 10, height: 10)
                    .opacity(camera.isRecording && blink ? 0.25 : 1)
                Text(camera.isRecording ? Format.duration(camera.elapsed) : "READY")
                    .font(.system(size: 16, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.white)
                if camera.isRecording && maxDuration > 0 {
                    Text("/ \(Format.duration(Double(maxDuration * 60)))")
                        .font(.system(size: 13, weight: .medium, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.6))
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(Capsule().fill(Color.black.opacity(0.5)))

            Spacer()

            Text("\(quality.badge) · \(frameRate) FPS")
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.gold)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Capsule().fill(Color.black.opacity(0.5)))
        }
        .padding(.top, 8)
    }

    private var sideButtons: some View {
        VStack(spacing: 12) {
            if camera.hasTorch {
                CircleIconButton(systemName: camera.torchOn ? "bolt.fill" : "bolt.slash.fill",
                                 active: camera.torchOn) { camera.toggleTorch() }
            }
            CircleIconButton(systemName: "arrow.triangle.2.circlepath.camera") {
                camera.switchCamera()
            }
            .disabled(camera.isRecording)
            .opacity(camera.isRecording ? 0.4 : 1)
            CircleIconButton(systemName: showPreview ? "eye.fill" : "eye.slash.fill", active: !showPreview) {
                showPreview.toggle()
            }
            CircleIconButton(systemName: "moon.fill") {
                camera.blackScreenActive = true
            }
        }
    }

    // MARK: - Bottom

    private var bottomControls: some View {
        VStack(spacing: 18) {
            if camera.maxZoom > 1 {
                zoomChips
            }
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Free")
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.5))
                    Text(freeSpace.map(Format.bytes) ?? "—")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white)
                }
                .frame(width: 80, alignment: .leading)

                Spacer()
                recordButton
                Spacer()

                Button {
                    camera.blackScreenActive = true
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: "iphone.slash")
                            .font(.system(size: 20, weight: .semibold))
                        Text("Black")
                            .font(.caption2.weight(.semibold))
                    }
                    .foregroundStyle(.white)
                    .frame(width: 80, alignment: .trailing)
                }
            }
        }
    }

    private var zoomChips: some View {
        let options: [CGFloat] = [1, 2, 3, 5].filter { $0 <= camera.maxZoom }
        return HStack(spacing: 8) {
            ForEach(options, id: \.self) { value in
                let selected = abs(camera.zoomFactor - value) < 0.05
                Button {
                    withAnimation { camera.setZoom(value) }
                } label: {
                    Text(selected ? String(format: "%.0fx", value) : String(format: "%.0f", value))
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(selected ? Theme.gold : .white)
                        .frame(width: 38, height: 38)
                        .background(Circle().fill(Color.black.opacity(0.5)))
                }
            }
        }
    }

    private var recordButton: some View {
        Button {
            camera.toggleRecording()
        } label: {
            ZStack {
                Circle()
                    .stroke(Theme.gold, lineWidth: 4)
                    .frame(width: 80, height: 80)
                RoundedRectangle(cornerRadius: camera.isRecording ? 8 : 33, style: .continuous)
                    .fill(Theme.recordRed)
                    .frame(width: camera.isRecording ? 32 : 66, height: camera.isRecording ? 32 : 66)
            }
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: camera.isRecording)
        }
        .disabled(camera.authorization != .authorized)
        .accessibilityLabel(camera.isRecording ? "Stop recording" : "Start recording")
    }
}

struct PermissionDeniedView: View {
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "video.slash.fill")
                .font(.system(size: 44))
                .foregroundStyle(Theme.gold)
            Text("Camera access is off")
                .font(.title3.bold())
                .foregroundStyle(.white)
            Text("Allow camera and microphone access in Settings to start recording.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.white.opacity(0.7))
                .padding(.horizontal, 32)
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            .buttonStyle(.borderedProminent)
            .tint(Theme.gold)
            .foregroundStyle(.black)
        }
    }
}
