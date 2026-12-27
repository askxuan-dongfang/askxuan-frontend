import Foundation

// Preserve the transfer path and query exactly. The gateway sends root-relative URLs.
enum MasterMedia {
    static func url(_ raw: String, base: URL) -> URL? {
        guard !raw.isEmpty, !raw.hasPrefix("//"),
              let origin = URL(string: "/", relativeTo: base)?.absoluteURL,
              let url = URL(string: raw, relativeTo: origin)?.absoluteURL,
              ["https", "http"].contains(url.scheme?.lowercased() ?? ""),
              url.host != nil, url.user == nil, url.password == nil else { return nil }
        return url
    }

    enum Issue: String, LocalizedError {
        case image = "请选择有效图片，每张不能超过 8 MB"
        case video = "请选择 MP4 或 MOV 视频，大小不能超过 32 MB"
        case text = "请填写标题，标题最多 120 字，正文最多 10000 字"
        case images = "图文需要 1 至 9 张不同的图片"
        case missingVideo = "请先上传视频素材"
        var errorDescription: String? { rawValue }
    }

    static func credential(for data: Data, video: Bool) throws -> MediaUploadCredentialRequest {
        let mime: String
        let name: String
        if video {
            guard (12...(32 << 20)).contains(data.count), data.dropFirst(4).starts(with: "ftyp".utf8) else { throw Issue.video }
            let brand = data.dropFirst(8).prefix(4)
            if brand.elementsEqual("qt  ".utf8) {
                mime = "video/quicktime"
                name = "video.mov"
            } else {
                guard !brand.elementsEqual("M4A ".utf8), !brand.elementsEqual("M4B ".utf8) else { throw Issue.video }
                mime = "video/mp4"
                name = "video.mp4"
            }
        } else {
            guard (1...(8 << 20)).contains(data.count) else { throw Issue.image }
            if data.starts(with: [0xff, 0xd8, 0xff]) { mime = "image/jpeg"; name = "photo.jpg" }
            else if data.starts(with: [137, 80, 78, 71, 13, 10, 26, 10]) { mime = "image/png"; name = "photo.png" }
            else if data.starts(with: "GIF8".utf8) { mime = "image/gif"; name = "photo.gif" }
            else if data.starts(with: "RIFF".utf8), data.dropFirst(8).starts(with: "WEBP".utf8) {
                mime = "image/webp"; name = "photo.webp"
            } else { throw Issue.image }
        }
        return MediaUploadCredentialRequest(fileName: name, mediaType: video ? "video" : "image",
                                            contentType: mime, fileSize: Int64(data.count))
    }
}

// The editable IDs are independent of preview availability. A failed preview never deletes an asset.
struct MasterPostDraft: Equatable {
    var editingID: String?
    var type = "video"
    var title = ""
    var content = ""
    var beliefCode = ""
    var images: [Int64] = []
    var videoID: Int64?
    var coverID: Int64?

    init() {}

    init(_ post: MasterCommunityPost) {
        editingID = post.id
        type = post.type
        title = post.title
        content = post.content
        beliefCode = post.beliefCode
        let assets = post.assets.sorted { $0.sort < $1.sort }
        if type == "article" {
            images = assets.map(\.mediaId)
        } else {
            videoID = assets.first { $0.assetType == "video" }?.mediaId
            coverID = post.coverMediaId > 0 ? post.coverMediaId : assets.first { $0.assetType == "image" }?.mediaId
        }
    }

    var previewIDs: [Int64] {
        type == "video" ? [videoID, coverID].compactMap { $0 } : images
    }

    mutating func moveEarlier(_ id: Int64) {
        guard let index = images.firstIndex(of: id), index > 0 else { return }
        images.swapAt(index, index - 1)
    }

    func request(submit: Bool) throws -> MasterContentCreateRequest {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let content = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (1...120).contains(title.unicodeScalars.count), content.unicodeScalars.count <= 10000 else {
            throw MasterMedia.Issue.text
        }
        let assets: [MasterContentAsset]
        if type == "video" {
            guard let videoID, videoID > 0 else { throw MasterMedia.Issue.missingVideo }
            assets = [.init(mediaId: videoID, assetType: "video", sort: 0)]
        } else {
            guard (1...9).contains(images.count), Set(images).count == images.count, images.allSatisfy({ $0 > 0 }) else {
                throw MasterMedia.Issue.images
            }
            assets = images.enumerated().map { .init(mediaId: $0.element, assetType: "image", sort: $0.offset) }
        }
        return MasterContentCreateRequest(type: type, title: title, content: content,
                                          coverMediaId: type == "video" ? coverID : images.first,
                                          beliefCode: beliefCode.isEmpty ? nil : beliefCode, assets: assets, submit: submit)
    }
}
