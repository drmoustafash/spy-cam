import SwiftUI
import UIKit

enum Format {
    static func duration(_ t: TimeInterval) -> String {
        let total = max(0, Int(t))
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%02d:%02d", m, s)
    }

    static func bytes(_ b: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: b, countStyle: .file)
    }

    static let date: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .medium
        f.timeStyle = .short
        return f
    }()
}

enum Haptics {
    static func start() {
        guard Prefs.haptics else { return }
        UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
    }

    static func stop() {
        guard Prefs.haptics else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    static func error() {
        guard Prefs.haptics else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.error)
    }

    static func tick() {
        guard Prefs.haptics else { return }
        UISelectionFeedbackGenerator().selectionChanged()
    }
}

/// Dims the screen to zero for black-screen mode and puts it back afterwards.
enum Brightness {
    private static var saved: CGFloat?

    static func dim() {
        if saved == nil { saved = UIScreen.main.brightness }
        UIScreen.main.brightness = 0
    }

    static func restore() {
        guard let saved else { return }
        UIScreen.main.brightness = saved
        self.saved = nil
    }
}

extension Bundle {
    var appVersion: String {
        (infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.0.0"
    }
}
