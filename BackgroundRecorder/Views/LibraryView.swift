import SwiftUI
import AVKit

struct LibraryView: View {
    @EnvironmentObject private var store: RecordingStore

    @State private var editMode: EditMode = .inactive
    @State private var selection = Set<URL>()
    @State private var renaming: Recording?
    @State private var newName = ""
    @State private var pendingDelete: [Recording] = []
    @State private var showDeleteConfirm = false
    @State private var message: String?

    private var selectedRecordings: [Recording] {
        store.recordings.filter { selection.contains($0.url) }
    }

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("My Videos")
                .navigationDestination(for: Recording.self) { PlayerView(recording: $0) }
                .toolbar { toolbar }
                .environment(\.editMode, $editMode)
                .onAppear { store.reload() }
                .alert("Rename Video", isPresented: Binding(
                    get: { renaming != nil },
                    set: { if !$0 { renaming = nil } }
                )) {
                    TextField("Name", text: $newName)
                    Button("Save") { commitRename() }
                    Button("Cancel", role: .cancel) { renaming = nil }
                }
                .confirmationDialog(
                    pendingDelete.count == 1 ? "Delete this video?" : "Delete \(pendingDelete.count) videos?",
                    isPresented: $showDeleteConfirm, titleVisibility: .visible
                ) {
                    Button("Delete", role: .destructive) {
                        store.delete(pendingDelete)
                        selection.removeAll()
                        pendingDelete = []
                        editMode = .inactive
                    }
                } message: {
                    Text("This can't be undone.")
                }
                .alert("Videos", isPresented: Binding(
                    get: { message != nil },
                    set: { if !$0 { message = nil } }
                )) {
                    Button("OK", role: .cancel) {}
                } message: {
                    Text(message ?? "")
                }
        }
    }

    @ViewBuilder
    private var content: some View {
        if store.recordings.isEmpty {
            VStack(spacing: 14) {
                Image(systemName: "video.badge.plus")
                    .font(.system(size: 48))
                    .foregroundStyle(Theme.gold)
                Text("No videos yet")
                    .font(.title3.bold())
                Text("Your recordings will appear here.")
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.background.ignoresSafeArea())
        } else {
            List(selection: $selection) {
                Section {
                    ForEach(store.recordings) { recording in
                        NavigationLink(value: recording) {
                            RecordingRow(recording: recording)
                        }
                        .contextMenu { menuItems(for: recording) }
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) {
                                confirmDelete([recording])
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                            Button {
                                startRename(recording)
                            } label: {
                                Label("Rename", systemImage: "pencil")
                            }
                            .tint(.orange)
                        }
                    }
                } header: {
                    Text("\(store.recordings.count) videos · \(Format.bytes(store.totalSize))")
                }
            }
            .listStyle(.insetGrouped)
            .refreshable { store.reload() }
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .navigationBarTrailing) {
            if !store.recordings.isEmpty {
                Button(editMode.isEditing ? "Done" : "Select") {
                    withAnimation {
                        editMode = editMode.isEditing ? .inactive : .active
                        selection.removeAll()
                    }
                }
            }
        }
        ToolbarItemGroup(placement: .bottomBar) {
            if editMode.isEditing {
                ShareLink(items: selectedRecordings.map(\.url)) {
                    Label("Share", systemImage: "square.and.arrow.up")
                }
                .disabled(selection.isEmpty)
                Spacer()
                Text(selection.isEmpty ? "Select videos" : "\(selection.count) selected")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Spacer()
                Button(role: .destructive) {
                    confirmDelete(selectedRecordings)
                } label: {
                    Label("Delete", systemImage: "trash")
                }
                .disabled(selection.isEmpty)
            }
        }
    }

    @ViewBuilder
    private func menuItems(for recording: Recording) -> some View {
        ShareLink(item: recording.url) {
            Label("Share", systemImage: "square.and.arrow.up")
        }
        Button {
            Task { await save(recording) }
        } label: {
            Label("Save to Photos", systemImage: "photo.on.rectangle")
        }
        Button {
            startRename(recording)
        } label: {
            Label("Rename", systemImage: "pencil")
        }
        Button(role: .destructive) {
            confirmDelete([recording])
        } label: {
            Label("Delete", systemImage: "trash")
        }
    }

    private func confirmDelete(_ items: [Recording]) {
        guard !items.isEmpty else { return }
        pendingDelete = items
        showDeleteConfirm = true
    }

    private func startRename(_ recording: Recording) {
        newName = recording.name
        renaming = recording
    }

    private func commitRename() {
        guard let recording = renaming else { return }
        do {
            try store.rename(recording, to: newName)
        } catch {
            message = error.localizedDescription
        }
        renaming = nil
    }

    @MainActor
    private func save(_ recording: Recording) async {
        do {
            try await RecordingStore.saveToPhotos(recording.url)
            message = "Saved to Photos."
        } catch {
            message = error.localizedDescription
        }
    }
}

struct RecordingRow: View {
    let recording: Recording

    @State private var thumbnail: UIImage?
    @State private var duration: Double?

    var body: some View {
        HStack(spacing: 12) {
            ZStack(alignment: .bottomTrailing) {
                Group {
                    if let thumbnail {
                        Image(uiImage: thumbnail)
                            .resizable()
                            .scaledToFill()
                    } else {
                        ZStack {
                            Color.white.opacity(0.06)
                            Image(systemName: "video.fill").foregroundStyle(.secondary)
                        }
                    }
                }
                .frame(width: 84, height: 60)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                if let duration {
                    Text(Format.duration(duration))
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.black.opacity(0.7)))
                        .padding(4)
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(recording.name)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Text(Format.date.string(from: recording.createdAt))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(Format.bytes(recording.fileSize))
                    .font(.caption)
                    .foregroundStyle(Theme.gold)
            }
        }
        .padding(.vertical, 4)
        .task(id: recording.url) {
            thumbnail = await MediaInfo.shared.thumbnail(for: recording.url)
            duration = await MediaInfo.shared.duration(for: recording.url)
        }
    }
}

struct PlayerView: View {
    let recording: Recording

    @EnvironmentObject private var store: RecordingStore
    @Environment(\.dismiss) private var dismiss
    @State private var player: AVPlayer?
    @State private var showDeleteConfirm = false
    @State private var message: String?

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let player {
                VideoPlayer(player: player)
            }
        }
        .navigationTitle(recording.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .navigationBarTrailing) {
                ShareLink(item: recording.url)
                Menu {
                    Button {
                        Task { await save() }
                    } label: {
                        Label("Save to Photos", systemImage: "photo.on.rectangle")
                    }
                    Button(role: .destructive) {
                        showDeleteConfirm = true
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
        .onAppear {
            if player == nil {
                let newPlayer = AVPlayer(url: recording.url)
                player = newPlayer
                newPlayer.play()
            }
        }
        .onDisappear { player?.pause() }
        .confirmationDialog("Delete this video?", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                player?.pause()
                store.delete([recording])
                dismiss()
            }
        }
        .alert("Video", isPresented: Binding(
            get: { message != nil },
            set: { if !$0 { message = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(message ?? "")
        }
    }

    @MainActor
    private func save() async {
        do {
            try await RecordingStore.saveToPhotos(recording.url)
            message = "Saved to Photos."
        } catch {
            message = error.localizedDescription
        }
    }
}
