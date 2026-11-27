import SwiftUI

enum Theme {
    static let gold = Color(red: 0.96, green: 0.74, blue: 0.22)
    static let amber = Color(red: 0.98, green: 0.55, blue: 0.10)
    static let recordRed = Color(red: 0.94, green: 0.16, blue: 0.16)
    static let navyTop = Color(red: 0.13, green: 0.17, blue: 0.23)
    static let navyBottom = Color(red: 0.18, green: 0.24, blue: 0.32)

    static let background = LinearGradient(
        colors: [Color(white: 0.115), Color(white: 0.045)],
        startPoint: .top, endPoint: .bottom)
}

/// The app's logo: a camcorder on a navy tile with a REC badge.
struct AppLogo: View {
    var size: CGFloat = 120

    var body: some View {
        let corner = size * 0.24
        ZStack {
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .fill(LinearGradient(colors: [Theme.navyTop, Theme.navyBottom],
                                     startPoint: .top, endPoint: .bottom))
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .strokeBorder(Color.white.opacity(0.9), lineWidth: max(1.5, size * 0.025))
            Image(systemName: "video.fill")
                .font(.system(size: size * 0.42, weight: .bold))
                .foregroundStyle(.white)
                .offset(x: size * 0.02, y: size * 0.04)
            HStack(spacing: size * 0.02) {
                Circle().fill(Theme.recordRed).frame(width: size * 0.07, height: size * 0.07)
                Text("REC")
                    .font(.system(size: size * 0.075, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
            }
            .padding(.horizontal, size * 0.035)
            .padding(.vertical, size * 0.015)
            .background(Capsule().fill(Color.black.opacity(0.75)))
            .offset(x: -size * 0.05, y: -size * 0.26)
        }
        .frame(width: size, height: size)
    }
}

/// Small capsule label used on the splash and recorder screens.
struct PillLabel: View {
    let text: String
    var font: Font = .system(size: 15, weight: .medium)

    var body: some View {
        Text(text)
            .font(font)
            .foregroundStyle(.white.opacity(0.85))
            .padding(.horizontal, 18)
            .padding(.vertical, 9)
            .background(Capsule().fill(Color.white.opacity(0.07)))
            .overlay(Capsule().stroke(Theme.gold.opacity(0.45), lineWidth: 1))
    }
}

struct CircleIconButton: View {
    let systemName: String
    var active = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(active ? Color.black : Color.white)
                .frame(width: 46, height: 46)
                .background(Circle().fill(active ? Theme.gold : Color.black.opacity(0.45)))
                .overlay(Circle().stroke(Color.white.opacity(0.15), lineWidth: 1))
        }
    }
}

struct PrivacyCover: View {
    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            AppLogo(size: 96)
        }
    }
}
