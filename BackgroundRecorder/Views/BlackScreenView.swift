import SwiftUI
import UIKit

/// Full-screen black overlay that makes the phone look switched off while
/// the camera keeps recording. Long-press to leave; double-tap to start/stop.
struct BlackScreenView: View {
    @EnvironmentObject private var camera: CameraManager
    @AppStorage(Prefs.Key.showTimerOnBlack) private var showTimer = false
    @AppStorage(Prefs.Key.dimBrightness) private var dimBrightness = true

    @State private var showHint = true

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if showHint {
                VStack(spacing: 8) {
                    Image(systemName: "moon.fill").font(.title2)
                    Text("Black screen on").font(.headline)
                    Text("Long-press to exit\nDouble-tap to start or stop recording")
                        .font(.footnote)
                        .multilineTextAlignment(.center)
                }
                .foregroundStyle(.white.opacity(0.35))
                .transition(.opacity)
            }

            if showTimer {
                VStack {
                    Spacer()
                    HStack(spacing: 6) {
                        Circle()
                            .fill(camera.isRecording ? Theme.recordRed : Color.gray)
                            .frame(width: 5, height: 5)
                        Text(camera.isRecording ? Format.duration(camera.elapsed) : "--:--")
                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                    }
                    .foregroundStyle(.white.opacity(0.2))
                    .padding(.bottom, 8)
                }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture(count: 2) {
            camera.toggleRecording()
        }
        .onLongPressGesture(minimumDuration: 1.0) {
            Haptics.tick()
            camera.blackScreenActive = false
        }
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            if dimBrightness { Brightness.dim() }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
                withAnimation(.easeOut(duration: 0.6)) { showHint = false }
            }
        }
        .onDisappear {
            Brightness.restore()
            UIApplication.shared.isIdleTimerDisabled = camera.isRecording
        }
    }
}
