import AVFoundation
import PhotosUI
import QuickLook
import SwiftUI
import UniformTypeIdentifiers

struct ChatUpload {
    static let limit = 20 << 20
    let name: String
    let mime: String
    let bytes: Data
    var duration: TimeInterval = 0

    enum Failure: LocalizedError {
        case invalidSize, invalidFile, microphone
        var errorDescription: String? {
            switch self {
            case .invalidSize: L10n.text("请上传不超过 20 MB 的非空文件")
            case .invalidFile: L10n.text("无法读取附件，请重新选择")
            case .microphone: L10n.text("请在系统设置中允许麦克风访问")
            }
        }
    }

    static func document(_ url: URL) throws -> Self {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let info = try url.resourceValues(forKeys: [.fileSizeKey, .contentTypeKey])
        guard (info.fileSize ?? 0) <= limit else { throw Failure.invalidSize }
        return ChatUpload(name: url.lastPathComponent, mime: info.contentType?.preferredMIMEType ?? "application/octet-stream",
                          bytes: try Data(contentsOf: url, options: .mappedIfSafe))
    }

    static func photo(_ item: PhotosPickerItem) async throws -> Self {
        guard let data = try await item.loadTransferable(type: Data.self) else { throw Failure.invalidFile }
        if item.supportedContentTypes.contains(where: { $0.conforms(to: .movie) }) {
            return ChatUpload(name: "video.mp4", mime: "video/mp4", bytes: data)
        }
        guard let image = UIImage(data: data) else { throw Failure.invalidFile }
        let preview = await image.byPreparingThumbnail(ofSize: CGSize(width: 2304, height: 2304)) ?? image
        guard let jpeg = preview.jpegData(compressionQuality: 0.88) else { throw Failure.invalidFile }
        return ChatUpload(name: "photo.jpg", mime: "image/jpeg", bytes: jpeg)
    }
}

@MainActor final class ThreadRecorder: ObservableObject {
    @Published private(set) var started: Date?
    private var recorder: AVAudioRecorder?

    func start() async throws {
        guard await AVAudioApplication.requestRecordPermission() else { throw ChatUpload.Failure.microphone }
        let audio = AVAudioSession.sharedInstance()
        try audio.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
        try audio.setActive(true)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".m4a")
        let recorder = try AVAudioRecorder(url: url, settings: [
            AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44100, AVNumberOfChannelsKey: 1
        ])
        guard recorder.record(forDuration: 600) else { throw ChatUpload.Failure.invalidFile }
        self.recorder = recorder
        started = Date()
    }

    func finish() throws -> ChatUpload {
        guard let recorder, let started else { throw ChatUpload.Failure.invalidFile }
        recorder.stop()
        defer { cancel() }
        return ChatUpload(name: "voice.m4a", mime: "audio/mp4", bytes: try Data(contentsOf: recorder.url),
                          duration: min(600, max(0, Date().timeIntervalSince(started))))
    }

    func cancel() {
        guard let recorder else { return }
        recorder.stop()
        recorder.deleteRecording()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        self.recorder = nil
        started = nil
    }
}

struct ChatAttachmentView: View {
    let attachment: ThreadAttachment
    let thread: String
    @State private var preview: URL?
    @State private var thumbnail: UIImage?
    @State private var working = false
    @State private var failure = false

    var body: some View {
        Button {
            Task { await load(inline: false) }
        } label: {
            if let thumbnail {
                Image(uiImage: thumbnail).resizable().scaledToFit().frame(maxWidth: 226, maxHeight: 254)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            } else {
                HStack(spacing: 12) {
                    if working { ProgressView() }
                    else { Image(systemName: symbol).font(.title2) }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(attachment.name).lineLimit(2).truncationMode(.middle)
                        let size = ByteCountFormatter.string(fromByteCount: Int64(attachment.size), countStyle: .file)
                        Text(attachment.duration > 0 ? "\(Int(ceil(attachment.duration)))″ · \(size)" : size)
                            .font(.caption.monospacedDigit()).opacity(0.8)
                    }
                }
                .frame(minHeight: 44)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(attachment.name)
        .disabled(working)
        .task(id: attachment.id) { if attachment.kind == "image" { await load(inline: true) } }
        .quickLookPreview($preview)
        .onChange(of: preview) { old, current in
            if let old, current == nil { try? FileManager.default.removeItem(at: old.deletingLastPathComponent()) }
        }
        .alert(L10n.text("附件暂时无法打开，请重试"), isPresented: $failure) {
            Button(L10n.text("重试")) { Task { await load(inline: false) } }
            Button(L10n.text("取消"), role: .cancel) {}
        }
    }

    private var symbol: String {
        switch attachment.kind {
        case "image": "photo"
        case "video": "play.rectangle"
        case "audio": "waveform.circle"
        default: "doc"
        }
    }

    private func load(inline: Bool) async {
        guard !working else { return }
        working = true
        defer { working = false }
        do {
            let data = try await ChatNativeAPI.download(attachment, from: thread)
            try Task.checkCancellation()
            if inline {
                thumbnail = await UIImage(data: data)?.byPreparingThumbnail(ofSize: CGSize(width: 650, height: 760))
            } else {
                let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                let file = directory.appendingPathComponent((attachment.name as NSString).lastPathComponent)
                try data.write(to: file, options: [.atomic, .completeFileProtection])
                preview = file
            }
        } catch {
            if !inline && !Task.isCancelled { failure = true }
        }
    }
}
