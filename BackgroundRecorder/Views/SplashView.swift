import SwiftUI

struct SplashView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var camera: CameraManager
    @EnvironmentObject private var store: RecordingStore

    @State private var status = "Initializing..."
    @State private var spin = false
    @State private var glow = false
    @State private var appeared = false

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()

            VStack(spacing: 0) {
                Spacer()

                AppLogo(size: 124)
                    .background(
                        RoundedRectangle(cornerRadius: 30, style: .continuous)
                            .fill(Theme.amber.opacity(glow ? 0.55 : 0.3))
                            .blur(radius: glow ? 34 : 22)
                    )
                    .scaleEffect(appeared ? 1 : 0.85)
                    .opacity(appeared ? 1 : 0)

                Text(AppInfo.name)
                    .font(.system(size: 30, weight: .heavy, design: .rounded))
                    .kerning(1.2)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .padding(.horizontal, 24)
                    .padding(.top, 44)

                PillLabel(text: AppInfo.tagline, font: .system(size: 16, weight: .medium))
                    .padding(.top, 14)

                spinner
                    .padding(.top, 64)

                Text(status)
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(.white.opacity(0.85))
                    .padding(.horizontal, 26)
                    .padding(.vertical, 12)
                    .background(Capsule().fill(Color.black.opacity(0.35)))
                    .overlay(Capsule().stroke(Theme.gold.opacity(0.35), lineWidth: 1))
                    .padding(.top, 22)
                    .animation(.easeInOut, value: status)

                Spacer()

                Text("v\(Bundle.main.appVersion)")
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.4))
                    .padding(.horizontal, 18)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(Color.white.opacity(0.04)))
                    .padding(.bottom, 12)
            }
        }
        .onAppear {
            withAnimation(.spring(response: 0.7, dampingFraction: 0.7)) { appeared = true }
            withAnimation(.linear(duration: 1.1).repeatForever(autoreverses: false)) { spin = true }
            withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) { glow = true }
        }
        .task { await boot() }
    }

    private var spinner: some View {
        ZStack {
            Circle().fill(Theme.gold.opacity(0.1))
            Circle().stroke(Theme.gold.opacity(0.55), lineWidth: 2)
            Circle()
                .trim(from: 0, to: 0.12)
                .stroke(Theme.gold, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .padding(16)
                .rotationEffect(.degrees(spin ? 360 : 0))
        }
        .frame(width: 56, height: 56)
    }

    @MainActor
    private func boot() async {
        let start = Date()
        store.reload()
        try? await Task.sleep(nanoseconds: 400_000_000)
        status = "Preparing camera..."
        await camera.prepare()
        status = camera.authorization == .authorized ? "Ready" : "Camera access needed"

        let remaining = 1.8 - Date().timeIntervalSince(start)
        if remaining > 0 {
            try? await Task.sleep(nanoseconds: UInt64(remaining * 1_000_000_000))
        }
        appState.finishSplash()
    }
}
