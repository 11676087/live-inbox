import Foundation
import Observation
import Photos

struct TransferManifest: Decodable {
    let notes: [NotePacket]
}

struct NotePacket: Codable, Hashable, Identifiable {
    struct Picture: Codable, Hashable {
        struct Motion: Codable, Hashable {
            let photo: String
            let video: String
            let photoFilename: String?
            let videoFilename: String?
        }
        let asset: String
        let mime: String
        let filename: String?
        let motion: Motion?
    }

    let id: String
    let title: String
    let body: String
    let tags: [String]
    let version: Int
    var published: Double?
    let images: [Picture]
    var savedAssets: Set<String>?
    var localID: String { "\(id)-\(version)" }
    var topicText: String {
        tags.map { "#" + $0.trimmingCharacters(in: CharacterSet(charactersIn: "#")) }.joined(separator: " ")
    }

    var fullText: String {
        [title, body, topicText].filter { !$0.isEmpty }.joined(separator: "\n\n")
    }
}

enum InboxError: LocalizedError {
    case invalidLink, closed, photoAccess, unreadable, tooLarge
    var errorDescription: String? {
        switch self {
        case .invalidLink: "请扫描工作台生成的领取二维码，或粘贴完整领取链接。"
        case .closed: "无法领取。二维码可能已过期、被撤销，或者电脑工作台未运行。"
        case .photoAccess: "请在系统设置中允许 App 添加照片到相册。"
        case .unreadable: "有一份照片或实况资源无法识别。"
        case .tooLarge: "接收文件超过大小限制。"
        }
    }
}

final class NoRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

@MainActor
@Observable
final class InboxStore {
    var notes: [NotePacket] = []
    var status = ""
    var completed = 0
    var total = 0
    var busy = false

    private let files = FileManager.default
    private let session = URLSession(configuration: .ephemeral, delegate: NoRedirect(), delegateQueue: nil)
    private let root: URL

    init() {
        let appData = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        root = appData.appendingPathComponent("MobileInbox", isDirectory: true)
        do {
            try files.createDirectory(at: root, withIntermediateDirectories: true)
            for directory in try files.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) {
                let url = directory.appendingPathComponent("note.json")
                if let data = try? Data(contentsOf: url), let note = try? JSONDecoder().decode(NotePacket.self, from: data) {
                    notes.append(note)
                }
            }
            notes.sort { $0.title < $1.title }
        } catch {
            status = "无法读取本机缓存列表。"
        }
    }

    private func baseURL(_ link: String) throws -> URL {
        guard var parts = URLComponents(string: link.trimmingCharacters(in: .whitespacesAndNewlines)),
              let host = parts.host?.lowercased(), parts.user == nil, parts.password == nil,
              parts.query == nil, parts.fragment == nil,
              let scheme = parts.scheme,
              parts.path.range(of: "^/receive/[A-Za-z0-9_-]{43}$", options: .regularExpression) != nil else {
            throw InboxError.invalidLink
        }
        let numbers = host.split(separator: ".").compactMap { UInt8($0) }
        let local = numbers.count == 4 && (
            numbers[0] == 10 || (numbers[0] == 192 && numbers[1] == 168) ||
            (numbers[0] == 172 && (16...31).contains(numbers[1]))
        )
        let cloud = scheme == "https" && host.hasSuffix(".trycloudflare.com") && (parts.port == nil || parts.port == 443)
        guard cloud || (scheme == "http" && local && parts.port != nil) else { throw InboxError.invalidLink }
        parts.path = "/pull" + String(parts.path.dropFirst(8))
        guard let url = parts.url else { throw InboxError.invalidLink }
        return url
    }

    private func directory(_ note: NotePacket) -> URL {
        root.appendingPathComponent(note.localID, isDirectory: true)
    }

    private func save(_ note: NotePacket) throws {
        try JSONEncoder().encode(note).write(to: directory(note).appendingPathComponent("note.json"), options: .atomic)
        if let index = notes.firstIndex(where: { $0.localID == note.localID }) { notes[index] = note }
        else { notes.insert(note, at: 0) }
    }

    private func extensionFor(_ mime: String) -> String {
        switch mime {
        case "image/png": "png"
        case "image/heic": "heic"
        case "image/webp": "webp"
        default: "jpg"
        }
    }

    func mediaURL(_ note: NotePacket, _ item: NotePacket.Picture) -> URL {
        directory(note).appendingPathComponent(item.asset + "." + extensionFor(item.mime))
    }

    func motionURL(_ note: NotePacket, _ item: NotePacket.Picture.Motion) -> URL {
        directory(note).appendingPathComponent(item.video + ".mov")
    }

    private func resources(_ note: NotePacket) -> [String: String] {
        var result: [String: String] = [:]
        for item in note.images {
            result[item.asset] = extensionFor(item.mime)
            if let motion = item.motion {
                result[motion.photo] = "jpg"
                result[motion.video] = "mov"
            }
        }
        return result
    }

    private func validID(_ value: String) -> Bool {
        value.range(of: "^[a-f0-9]{32}$", options: .regularExpression) != nil
    }

    func receive(_ link: String, autoSave: Bool) async {
        guard !busy else { return }
        busy = true
        completed = 0
        total = 0
        defer { busy = false }
        do {
            status = "正在连接电脑工作台…"
            let base = try baseURL(link)
            let (data, response) = try await session.data(from: base)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw InboxError.closed }
            let manifest = try JSONDecoder().decode(TransferManifest.self, from: data)
            guard manifest.notes.count <= 32 else { throw InboxError.tooLarge }
            total = manifest.notes.reduce(0) { $0 + resources($1).count }
            status = "正在高速下载原文件…"
            for var note in manifest.notes {
                let list = resources(note)
                guard validID(note.id), note.version > 0, note.images.count <= 30, list.keys.allSatisfy(validID) else {
                    throw InboxError.unreadable
                }
                let target = directory(note)
                let existing = notes.first { $0.localID == note.localID }
                try files.createDirectory(at: target, withIntermediateDirectories: true)
                for (id, ext) in list {
                    let output = target.appendingPathComponent(id + "." + ext)
                    if !files.fileExists(atPath: output.path) {
                        let (temporary, reply) = try await session.download(from: base.appendingPathComponent("media").appendingPathComponent(id))
                        guard let http = reply as? HTTPURLResponse, http.statusCode == 200 else { throw InboxError.closed }
                        let size = try temporary.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
                        guard (1...95_000_000).contains(size) else { throw InboxError.tooLarge }
                        try files.moveItem(at: temporary, to: output)
                    }
                    completed += 1
                }
                note.savedAssets = existing?.savedAssets
                if let existing { note.published = existing.published }
                try save(note)
            }
            var request = URLRequest(url: base.appendingPathComponent("received"))
            request.httpMethod = "POST"
            _ = try? await session.data(for: request)
            status = "已接收 \(manifest.notes.count) 组作品。"
            if autoSave {
                for item in manifest.notes { try await savePhotos(item) }
                status = "✓ 已原文件配对写入系统相册（完整保留 iPhone 相机与镜头信息）！"
            }
        } catch {
            status = (error as? InboxError)?.errorDescription ?? "处理未完成，请检查网络、权限或二维码有效期。"
        }
    }

    /// 调用 PhotoKit 原生 PHAssetCreationRequest (.photo + .pairedVideo) 原字节入库，零转码保留全部 EXIF 与标准 IMG_XXXX 文件名
    func savePhotos(_ packet: NotePacket) async throws {
        let access = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard access == .authorized || access == .limited else { throw InboxError.photoAccess }
        var note = notes.first(where: { $0.localID == packet.localID }) ?? packet
        var saved = note.savedAssets ?? []
        for item in note.images {
            let marker = item.motion?.photo ?? item.asset
            if saved.contains(marker) { continue }
            let photo = if let motion = item.motion {
                directory(note).appendingPathComponent(motion.photo + ".jpg")
            } else { mediaURL(note, item) }
            let video = item.motion.map { motionURL(note, $0) }
            let desiredPhotoName = item.motion?.photoFilename ?? item.filename
            let desiredVideoName = item.motion?.videoFilename

            try await PHPhotoLibrary.shared().performChanges {
                let asset = PHAssetCreationRequest.forAsset()
                let photoOpts = PHAssetResourceCreationOptions()
                if let name = desiredPhotoName, !name.isEmpty {
                    photoOpts.originalFilename = name
                }
                asset.addResource(with: .photo, fileURL: photo, options: photoOpts)

                if let video {
                    let videoOpts = PHAssetResourceCreationOptions()
                    if let vname = desiredVideoName, !vname.isEmpty {
                        videoOpts.originalFilename = vname
                    }
                    asset.addResource(with: .pairedVideo, fileURL: video, options: videoOpts)
                }
            }
            saved.insert(marker)
            note.savedAssets = saved
            try save(note)
        }
    }

    func togglePublished(_ packet: NotePacket) throws {
        var note = notes.first(where: { $0.localID == packet.localID }) ?? packet
        note.published = note.published == nil ? Date().timeIntervalSince1970 : nil
        try save(note)
    }

    func remove(_ note: NotePacket) throws {
        try files.removeItem(at: directory(note))
        notes.removeAll { $0.localID == note.localID }
    }
}
