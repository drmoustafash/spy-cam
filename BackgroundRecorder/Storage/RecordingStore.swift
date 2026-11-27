import Foundation
import AVFoundation
import Photos
import UIKit

struct Recording: Identifiable, Hashable {
    let url: URL
    let createdAt: Date
    let fileSize: Int64

    var id: URL { url }
    var name: String { url.deletingPathExtension().lastPathComponent }
}

enum StoreError: LocalizedError {
    case nameTaken
    case photosDenied

    var errorDescription: String? {
        switch self {
        case .nameTaken: return "A video with that name already exists."
        case .photosDenied: return "Allow access to Photos in Settings to save videos there."
        }
    }
}

/// Videos are kept in Documents/Recordings, which also shows up in the
/// Files app under "On My iPhone".
final class RecordingStore: ObservableObject {
    @Published private(set) var recordings: [Recording] = []

    static var directory: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = docs.appendingPathComponent("Recordings", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    static func makeNewRecordingURL() -> URL {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
        let base = "Video \(formatter.string(from: Date()))"
        var url = directory.appendingPathComponent(base).appendingPathExtension("mov")
        var n = 2
        while FileManager.default.fileExists(atPath: url.path) {
            url = directory.appendingPathComponent("\(base) (\(n))").appendingPathExtension("mov")
            n += 1
        }
        return url
    }

    static var freeSpace: Int64? {
        let values = try? URL(fileURLWithPath: NSHomeDirectory())
            .resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return values?.volumeAvailableCapacityForImportantUsage
    }

    var totalSize: Int64 { recordings.reduce(0) { $0 + $1.fileSize } }

    func reload() {
        let keys: [URLResourceKey] = [.creationDateKey, .fileSizeKey]
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: Self.directory, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles])) ?? []
        recordings = urls
            .filter { ["mov", "mp4", "m4v"].contains($0.pathExtension.lowercased()) }
            .map { url in
                let values = try? url.resourceValues(forKeys: Set(keys))
                return Recording(url: url,
                                 createdAt: values?.creationDate ?? .distantPast,
                                 fileSize: Int64(values?.fileSize ?? 0))
            }
            .sorted { $0.createdAt > $1.createdAt }
    }

    func delete(_ items: [Recording]) {
        for item in items {
            try? FileManager.default.removeItem(at: item.url)
            MediaInfo.shared.forget(item.url)
        }
        reload()
    }

    func deleteAll() { delete(recordings) }

    func rename(_ recording: Recording, to newName: String) throws {
        let clean = newName
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
        guard !clean.isEmpty else { return }
        let destination = recording.url.deletingLastPathComponent()
            .appendingPathComponent(clean)
            .appendingPathExtension(recording.url.pathExtension)
        guard destination != recording.url else { return }
        if FileManager.default.fileExists(atPath: destination.path) { throw StoreError.nameTaken }
        try FileManager.default.moveItem(at: recording.url, to: destination)
        MediaInfo.shared.forget(recording.url)
        reload()
    }

    static func saveToPhotos(_ url: URL) async throws {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else { throw StoreError.photosDenied }
        try await PHPhotoLibrary.shared().performChanges {
            _ = PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url)
        }
    }
}

/// Cached thumbnails and durations for the library list.
final class MediaInfo {
    static let shared = MediaInfo()

    private let thumbnails = NSCache<NSURL, UIImage>()
    private let durations = NSCache<NSURL, NSNumber>()

    func thumbnail(for url: URL) async -> UIImage? {
        if let cached = thumbnails.object(forKey: url as NSURL) { return cached }
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 320, height: 320)
        guard let result = try? await generator.image(at: CMTime(seconds: 0.3, preferredTimescale: 600)) else {
            return nil
        }
        let image = UIImage(cgImage: result.image)
        thumbnails.setObject(image, forKey: url as NSURL)
        return image
    }

    func duration(for url: URL) async -> Double? {
        if let cached = durations.object(forKey: url as NSURL) { return cached.doubleValue }
        guard let time = try? await AVURLAsset(url: url).load(.duration) else { return nil }
        let seconds = time.seconds
        guard seconds.isFinite else { return nil }
        durations.setObject(NSNumber(value: seconds), forKey: url as NSURL)
        return seconds
    }

    func forget(_ url: URL) {
        thumbnails.removeObject(forKey: url as NSURL)
        durations.removeObject(forKey: url as NSURL)
    }
}
