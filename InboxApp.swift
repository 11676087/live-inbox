import AVKit
import SwiftUI
import UIKit
import VisionKit

@main
@MainActor
struct InboxApp: App {
    @State private var store = InboxStore()
    var body: some Scene {
        WindowGroup { InboxView(store: store) }
    }
}

private struct InboxView: View {
    enum Scope: String, CaseIterable { case pending = "待发布", published = "已发布", all = "全部" }

    var store: InboxStore
    @AppStorage("saveOnReceive") private var autoSave = true
    @State private var link = ""
    @State private var scanning = false
    @State private var scope = Scope.pending
    @State private var deleting: NotePacket?

    var visible: [NotePacket] {
        store.notes.filter { scope == .all || ($0.published == nil) == (scope == .pending) }
    }

    var body: some View {
        NavigationStack {
            List {
                Section("扫码原图导入（100% 保留相机与镜头 EXIF）") {
                    if DataScannerViewController.isSupported && DataScannerViewController.isAvailable {
                        Button("扫描电脑二维码", systemImage: "qrcode.viewfinder") { scanning = true }
                            .font(.headline)
                            .disabled(store.busy)
                    }
                    TextField("或粘贴电脑端领取链接", text: $link)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button("开始接收") { receive(link) }
                        .disabled(store.busy || link.isEmpty)
                    Toggle("接收后自动配对存入系统相册", isOn: $autoSave)
                    if store.busy { ProgressView(value: Double(store.completed), total: Double(max(1, store.total))) }
                    if !store.status.isEmpty { Text(store.status).font(.footnote).foregroundStyle(.secondary) }
                }

                Section {
                    Picker("显示", selection: $scope) {
                        ForEach(Scope.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }.pickerStyle(.segmented)
                    if visible.isEmpty {
                        Text("暂无已领取的实况或笔记记录。").foregroundStyle(.secondary)
                    }
                    ForEach(visible, id: \.localID) { item in
                        NavigationLink {
                            NoteView(store: store, original: item)
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(item.title).font(.headline)
                                Text("\(item.images.count) 张 · 版本 \(item.version)").font(.subheadline).foregroundStyle(.secondary)
                            }
                        }.swipeActions {
                            Button("删除", role: .destructive) { deleting = item }
                        }
                    }
                }
            }
            .navigationTitle("实况原图导入")
            .sheet(isPresented: $scanning) {
                QRScanner { output in
                    scanning = false
                    link = output
                    receive(output)
                } failed: {
                    scanning = false
                    store.status = "无法启动相机，请检查相机权限或直接粘贴领取链接。"
                }
                .ignoresSafeArea()
            }
            .confirmationDialog("删除这条本地记录？", isPresented: Binding(
                get: { deleting != nil }, set: { if !$0 { deleting = nil } }
            ), presenting: deleting) { item in
                Button("删除", role: .destructive) {
                    do { try store.remove(item) }
                    catch { store.status = "删除失败，请再试一次。" }
                }
            }
        }
    }

    private func receive(_ value: String) {
        Task { await store.receive(value, autoSave: autoSave) }
    }
}

private struct NoteView: View {
    var store: InboxStore
    let original: NotePacket
    @State private var result = ""
    @State private var saving = false

    private var note: NotePacket { store.notes.first { $0.localID == original.localID } ?? original }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(note.title).font(.title2.bold())
                if !note.body.isEmpty {
                    Text(note.body).textSelection(.enabled)
                }
                if !note.topicText.isEmpty {
                    Text(note.topicText).foregroundStyle(.purple)
                }
                HStack {
                    copy("标题", note.title)
                    copy("正文", note.body)
                    copy("话题", note.topicText)
                }
                copy("完整文案", note.fullText).buttonStyle(.borderedProminent)
                ForEach(Array(note.images.enumerated()), id: \.offset) { _, item in
                    if let image = UIImage(contentsOfFile: store.mediaURL(note, item).path) {
                        Image(uiImage: image).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    if let motion = item.motion {
                        DisclosureGroup("预览实况动效") {
                            VideoPlayer(player: AVPlayer(url: store.motionURL(note, motion)))
                                .frame(height: 220)
                        }
                    }
                }
                Button(saving ? "正在原文件入库…" : "保存图片与实况到相册", systemImage: "square.and.arrow.down") {
                    saving = true
                    Task {
                        defer { saving = false }
                        do {
                            try await store.savePhotos(note)
                            result = "✓ 已原文件写入系统相册，请打开相册查看 LIVE 标识与 iPhone 相机参数。"
                        } catch {
                            result = (error as? InboxError)?.errorDescription ?? "相册写入失败，已成功写入的照片会保留。"
                        }
                    }
                }.disabled(saving || note.images.isEmpty)
                Button(note.published == nil ? "标记已发布" : "改为待发布") {
                    do { try store.togglePublished(note) }
                    catch { result = "写入本地状态失败。" }
                }
                if !result.isEmpty { Text(result).font(.footnote).foregroundStyle(.secondary) }
            }.padding()
        }
        .navigationTitle("作品详情")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func copy(_ label: String, _ text: String) -> some View {
        Button("复制" + label) {
            UIPasteboard.general.string = text
            result = "已复制" + label
        }
    }
}

private struct QRScanner: UIViewControllerRepresentable {
    let found: (String) -> Void
    let failed: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(found: found) }
    func makeUIViewController(context: Context) -> DataScannerViewController {
        let view = DataScannerViewController(recognizedDataTypes: [.barcode(symbologies: [.qr])],
            qualityLevel: .balanced, recognizesMultipleItems: false, isHighlightingEnabled: true)
        view.delegate = context.coordinator
        DispatchQueue.main.async {
            do { try view.startScanning() } catch { failed() }
        }
        return view
    }
    func updateUIViewController(_ uiViewController: DataScannerViewController, context: Context) {}

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let found: (String) -> Void
        init(found: @escaping (String) -> Void) { self.found = found }
        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            for item in addedItems {
                if case let .barcode(code) = item, let value = code.payloadStringValue {
                    dataScanner.stopScanning()
                    found(value)
                    return
                }
            }
        }
    }
}
