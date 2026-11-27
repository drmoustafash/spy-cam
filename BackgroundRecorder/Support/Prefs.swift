import Foundation
import AVFoundation

/// App-wide constants. Change the name here to rebrand the app.
enum AppInfo {
    static let name = "Background Video Recorder"
    static let tagline = "Professional Background Recording"
}

enum VideoQuality: String, CaseIterable, Identifiable {
    case hd720, hd1080, uhd4K

    var id: String { rawValue }

    var title: String {
        switch self {
        case .hd720: return "HD 720p"
        case .hd1080: return "Full HD 1080p"
        case .uhd4K: return "4K Ultra HD"
        }
    }

    var badge: String {
        switch self {
        case .hd720: return "720p"
        case .hd1080: return "1080p"
        case .uhd4K: return "4K"
        }
    }

    var preset: AVCaptureSession.Preset {
        switch self {
        case .hd720: return .hd1280x720
        case .hd1080: return .hd1920x1080
        case .uhd4K: return .hd4K3840x2160
        }
    }

    var dimensions: (width: Int32, height: Int32) {
        switch self {
        case .hd720: return (1280, 720)
        case .hd1080: return (1920, 1080)
        case .uhd4K: return (3840, 2160)
        }
    }
}

enum CameraSide: String, CaseIterable, Identifiable {
    case back, front

    var id: String { rawValue }
    var title: String { self == .back ? "Back" : "Front" }
    var position: AVCaptureDevice.Position { self == .back ? .back : .front }
}

/// User preferences, stored in UserDefaults. Views bind to them with
/// `@AppStorage(Prefs.Key.xxx)`; non-view code reads the static accessors.
enum Prefs {
    enum Key {
        static let quality = "quality"
        static let frameRate = "frameRate"
        static let camera = "camera"
        static let recordAudio = "recordAudio"
        static let stabilization = "stabilization"
        static let hevc = "hevc"
        static let maxDuration = "maxDurationMinutes"
        static let startDelay = "startDelaySeconds"
        static let autoResume = "autoResume"
        static let autoSaveToPhotos = "autoSaveToPhotos"
        static let haptics = "haptics"
        static let volumeButton = "volumeButton"
        static let blackScreenOnRecord = "blackScreenOnRecord"
        static let dimBrightness = "dimBrightness"
        static let showTimerOnBlack = "showTimerOnBlack"
        static let showPreview = "showPreview"
        static let passcodeEnabled = "passcodeEnabled"
        static let biometrics = "biometrics"
        static let privacyScreen = "privacyScreen"
    }

    static let maxDurationOptions = [0, 5, 10, 15, 30, 60, 120]
    static let startDelayOptions = [0, 3, 5, 10, 30]

    static func registerDefaults() {
        UserDefaults.standard.register(defaults: [
            Key.quality: VideoQuality.hd1080.rawValue,
            Key.frameRate: 30,
            Key.camera: CameraSide.back.rawValue,
            Key.recordAudio: true,
            Key.stabilization: true,
            Key.hevc: true,
            Key.maxDuration: 0,
            Key.startDelay: 0,
            Key.autoResume: true,
            Key.autoSaveToPhotos: false,
            Key.haptics: true,
            Key.volumeButton: true,
            Key.blackScreenOnRecord: false,
            Key.dimBrightness: true,
            Key.showTimerOnBlack: false,
            Key.showPreview: true,
            Key.passcodeEnabled: false,
            Key.biometrics: true,
            Key.privacyScreen: true,
        ])
    }

    private static var d: UserDefaults { .standard }

    static var quality: VideoQuality { VideoQuality(rawValue: d.string(forKey: Key.quality) ?? "") ?? .hd1080 }
    static var frameRate: Int { d.integer(forKey: Key.frameRate) }
    static var camera: CameraSide { CameraSide(rawValue: d.string(forKey: Key.camera) ?? "") ?? .back }
    static var recordAudio: Bool { d.bool(forKey: Key.recordAudio) }
    static var stabilization: Bool { d.bool(forKey: Key.stabilization) }
    static var hevc: Bool { d.bool(forKey: Key.hevc) }
    static var maxDurationMinutes: Int { d.integer(forKey: Key.maxDuration) }
    static var startDelay: Int { d.integer(forKey: Key.startDelay) }
    static var autoResume: Bool { d.bool(forKey: Key.autoResume) }
    static var autoSaveToPhotos: Bool { d.bool(forKey: Key.autoSaveToPhotos) }
    static var haptics: Bool { d.bool(forKey: Key.haptics) }
    static var blackScreenOnRecord: Bool { d.bool(forKey: Key.blackScreenOnRecord) }
    static var passcodeEnabled: Bool {
        get { d.bool(forKey: Key.passcodeEnabled) }
        set { d.set(newValue, forKey: Key.passcodeEnabled) }
    }
}
