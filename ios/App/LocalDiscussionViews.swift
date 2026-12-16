import SwiftUI

final class LocalDiscussionStore: ObservableObject {
    static let shared = LocalDiscussionStore()

    private let defaults: UserDefaults
    @Published private var library: LocalDiscussionLibrary {
        didSet { library.save(to: defaults) }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        library = LocalDiscussionLibrary.load(from: defaults)
    }

    var isEmpty: Bool { library.isEmpty }

    var settings: LocalDanmakuSettings {
        get { library.settings }
        set { library.settings = newValue }
    }

    func entries(for key: LocalDiscussionKey) -> [LocalDiscussionEntry] { library[key] }

    func add(_ draft: String, to key: LocalDiscussionKey, at seconds: Double? = nil) -> Bool {
        library.add(draft, to: key, at: seconds)
    }

    func delete(_ id: UUID, from key: LocalDiscussionKey) { library.remove(id, from: key) }

    func clear(_ key: LocalDiscussionKey) { library.clear(key) }

    func clearAll() { library.clearAll() }
}

struct LocalDanmakuOverlay: View {
    @ObservedObject var store: LocalDiscussionStore
    let key: LocalDiscussionKey
    let currentTime: Double
    var seekRevision = 0
    var isPlaying = true
    var playbackTime: (() -> Double)? = nil

    var body: some View {
        LocalDanmakuCanvas(entries: store.entries(for: key), settings: store.settings,
                           currentTime: currentTime, seekRevision: seekRevision,
                           isPlaying: isPlaying, playbackTime: playbackTime)
            .id(key)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

private struct LocalDanmakuCanvas: View {
    let entries: [LocalDiscussionEntry]
    let settings: LocalDanmakuSettings
    let currentTime: Double
    let seekRevision: Int
    let isPlaying: Bool
    let playbackTime: (() -> Double)?
    @State private var window = LocalDanmakuWindow()

    var body: some View {
        Group {
            if settings.isEnabled, !entries.isEmpty {
                TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !isPlaying)) { _ in
                    let time = playbackTime?() ?? currentTime
                    Canvas { context, size in
                        draw(in: context, size: size, time: time)
                    }
                }
                .opacity(settings.opacity)
                .clipped()
            }
        }
        .onAppear(perform: updateWindow)
        .onChange(of: currentTime) { _ in updateWindow() }
        .onChange(of: seekRevision) { _ in updateWindow() }
    }

    private func updateWindow() {
        window.observe(time: currentTime, seekRevision: seekRevision)
    }

    private func draw(in context: GraphicsContext, size: CGSize, time: Double) {
        guard size.width > 0, size.height >= 24 else { return }
        let laneHeight: CGFloat = 24
        let inset: CGFloat = 6
        let laneCount = max(1, Int((size.height * settings.area.rawValue - inset) / laneHeight))
        let pointsPerSecond = max(size.width, 260) / settings.speed.rawValue
        let measurement = CGSize(width: 1_800, height: laneHeight)
        let indices = window.visibleIndices(in: entries, at: time,
                                            lookBack: (size.width + measurement.width) / pointsPerSecond)
        var nextEdge = Array(repeating: CGFloat.infinity, count: laneCount)
        var context = context
        context.addFilter(.shadow(color: .black, radius: 2, x: 0, y: 1))

        for index in indices.reversed() {
            let entry = entries[index]
            guard let seconds = entry.seconds else { continue }
            let lane = index % laneCount
            let x = size.width - (time - seconds) * pointsPerSecond
            let text = context.resolve(Text(entry.text).font(.system(size: 15, weight: .semibold))
                .foregroundColor(.white))
            let width = text.measure(in: measurement).width
            guard x + width > 0, x + width + 12 <= nextEdge[lane] else { continue }
            let y = inset + (CGFloat(lane) + 0.5) * laneHeight
            context.draw(text, at: CGPoint(x: x, y: y), anchor: .leading)
            nextEdge[lane] = x
        }
    }
}

struct LocalDiscussionPanel: View {
    @ObservedObject var store: LocalDiscussionStore
    let filmKey: LocalDiscussionKey
    let episodeKey: LocalDiscussionKey?
    let currentTime: Double
    var playbackTime: (() -> Double)? = nil
    let onSeek: (Double) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var section = SectionChoice.danmaku
    @State private var danmakuDraft = ""
    @State private var commentDraft = ""
    @State private var confirmClear = false
    @State private var clearTarget: ClearTarget?

    private enum SectionChoice { case danmaku, comments }

    private enum ClearTarget {
        case scope(LocalDiscussionKey)
        case all

        var title: String {
            switch self {
            case .scope(let key): return key.episodeID == nil ? "清空本片评论" : "清空本集弹幕"
            case .all: return "清空所有本机弹幕和评论"
            }
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if episodeKey != nil {
                    Picker("本机内容", selection: $section) {
                        Text("弹幕").tag(SectionChoice.danmaku)
                        Text("影片评论").tag(SectionChoice.comments)
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal)
                    .padding(.top, 8)
                }

                Form {
                    if section == .danmaku, let episodeKey {
                        danmakuComposer(for: episodeKey)
                        entriesSection(for: episodeKey)
                        danmakuSettings
                    } else {
                        commentComposer
                        entriesSection(for: filmKey)
                    }
                }
            }
            .navigationTitle("本机弹幕与评论")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Menu {
                        Button(ClearTarget.all.title, role: .destructive) { requestClear(.all) }
                            .disabled(store.isEmpty)
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .accessibilityLabel("管理本机记录")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
            .confirmationDialog(clearTarget?.title ?? "清空本机记录", isPresented: $confirmClear,
                                titleVisibility: .visible, presenting: clearTarget) { target in
                Button(target.title, role: .destructive) {
                    switch target {
                    case .scope(let key): store.clear(key)
                    case .all: store.clearAll()
                    }
                }
            }
            .onChange(of: episodeKey) { _ in danmakuDraft = "" }
        }
    }

    private func danmakuComposer(for key: LocalDiscussionKey) -> some View {
        Section {
            TextField("输入弹幕（最多 \(key.characterLimit) 字）", text: $danmakuDraft)
                .accessibilityIdentifier("local-danmaku-input")
            TimelineView(.periodic(from: .now, by: 0.25)) { _ in
                let time = playbackTime?() ?? currentTime
                LabeledContent("播放位置", value: timestamp(time))
                    .monospacedDigit()
            }
            Button("保存弹幕") {
                if store.add(danmakuDraft, to: key, at: playbackTime?() ?? currentTime) {
                    danmakuDraft = ""
                }
            }
            .accessibilityIdentifier("local-danmaku-save")
            .disabled(key.normalizedText(danmakuDraft) == nil || !currentTime.isFinite || currentTime < 0)
        } header: {
            Text("在当前播放位置添加弹幕")
        } footer: {
            Text("弹幕仅保存在这台设备上，按剧集显示。")
        }
    }

    private var commentComposer: some View {
        Section {
            TextField("输入评论（最多 \(filmKey.characterLimit) 字）", text: $commentDraft, axis: .vertical)
                .lineLimit(2...4)
                .accessibilityIdentifier("local-comment-input")
            Button("保存评论") {
                if store.add(commentDraft, to: filmKey) { commentDraft = "" }
            }
            .accessibilityIdentifier("local-comment-save")
            .disabled(filmKey.normalizedText(commentDraft) == nil)
        } header: {
            Text("写影片评论")
        } footer: {
            Text("影片评论仅保存在这台设备上。")
        }
    }

    private var danmakuSettings: some View {
        Section("弹幕设置") {
            Toggle("显示本机弹幕", isOn: $store.settings.isEnabled)
            Slider(value: $store.settings.opacity, in: 0.1...1, step: 0.05) {
                Text("不透明度")
            }
            LabeledContent("不透明度", value: store.settings.opacity.formatted(.percent))
            Picker("显示区域", selection: $store.settings.area) {
                Text("顶部四分之一").tag(LocalDanmakuSettings.Area.quarter)
                Text("顶部一半").tag(LocalDanmakuSettings.Area.half)
                Text("全屏").tag(LocalDanmakuSettings.Area.full)
            }
            Picker("滚动速度", selection: $store.settings.speed) {
                Text("慢").tag(LocalDanmakuSettings.Speed.slow)
                Text("正常").tag(LocalDanmakuSettings.Speed.normal)
                Text("快").tag(LocalDanmakuSettings.Speed.fast)
            }
        }
    }

    private func entriesSection(for key: LocalDiscussionKey) -> some View {
        let entries = store.entries(for: key)
        let timed = key.episodeID != nil
        return Section(timed ? "本集弹幕" : "本片评论") {
            if entries.isEmpty {
                Text(timed ? "暂无本机弹幕" : "暂无本机评论")
                    .foregroundStyle(.secondary)
            }
            ForEach(timed ? entries : Array(entries.reversed())) { entry in
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(entry.text)
                        if let seconds = entry.seconds {
                            Button {
                                onSeek(seconds)
                                dismiss()
                            } label: {
                                Label(timestamp(seconds), systemImage: "play.circle")
                                    .monospacedDigit()
                            }
                            .buttonStyle(.borderless)
                            .font(.footnote)
                            .accessibilityLabel("跳转到 \(timestamp(seconds))")
                        } else {
                            Text(entry.createdAt, format: .dateTime.year().month().day())
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    Button(role: .destructive) { store.delete(entry.id, from: key) } label: {
                        Image(systemName: "trash")
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel(timed ? "删除弹幕" : "删除评论")
                }
            }
            if !entries.isEmpty {
                Button(ClearTarget.scope(key).title, role: .destructive) { requestClear(.scope(key)) }
            }
        }
    }

    private func requestClear(_ target: ClearTarget) {
        clearTarget = target
        confirmClear = true
    }

    private func timestamp(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0, seconds < Double(Int64.max) else { return "--:--" }
        let total = Int64(seconds)
        if total >= 3_600 {
            return String(format: "%lld:%02lld:%02lld", total / 3_600, total / 60 % 60, total % 60)
        }
        return String(format: "%02lld:%02lld", total / 60, total % 60)
    }
}
