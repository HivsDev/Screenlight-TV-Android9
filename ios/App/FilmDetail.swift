import AVFoundation
import SwiftUI
import UIKit

struct FilmDetail: View {
    let film: Film
    var resumeOnAppear = false
    @EnvironmentObject private var history: HistoryStore
    @EnvironmentObject private var catalog: CatalogStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @AppStorage("screenlight.autoContinue") private var autoContinue = true
    @StateObject private var playback = PlaybackSession()
    @StateObject private var discussion = LocalDiscussionStore.shared
    @State private var chosenLine: Int?
    @State private var playbackRate: Float = 1
    @State private var showingEpisodes = false
    @State private var showingSummary = false
    @State private var showingDiscussion = false
    @State private var didAppear = false
    @State private var expandedPlayer = false
    @State private var landscapePlayer = false
    @State private var controlsVisible = true
    @State private var controlsLocked = false
    @State private var downloading = false
    @State private var downloadNotice: String?
    @State private var downloadedSource: URL?

    private let speeds: [Float] = [0.5, 1, 1.25, 1.5, 2, 3]
    private let background = Color(white: 14.0 / 255.0)
    private let accent = Color(red: 244.0 / 255.0, green: 112.0 / 255.0, blue: 68.0 / 255.0)
    private let playerAspect: CGFloat = 16.0 / 9.0

    private var lines: [Line] { film.lines ?? [] }
    private var record: WatchRecord? { history.records.first { $0.id == film.id } }

    private var selectedLine: Int? {
        chosenLine ?? playback.request?.lineIndex ?? record?.selection(in: film)?.line ??
            lines.firstIndex { !$0.episodes.isEmpty } ?? lines.indices.first
    }

    var body: some View {
        GeometryReader { geometry in
            let compact = verticalSizeClass == .compact
            let layout = compact ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))
            layout {
                playerSurface
                    .frame(width: compact && !expandedPlayer ? min(geometry.size.width * 0.57, geometry.size.height * playerAspect) : nil)
                    .frame(height: expandedPlayer ? geometry.size.height : (compact ? nil : 240))

                if !expandedPlayer {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 10) {
                            filmInfo
                            if let selectedLine { episodeSection(for: selectedLine) }
                            recommendations
                        }
                        .padding(.bottom, 20)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .foregroundStyle(.white)
        .background(background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .environment(\.colorScheme, .dark)
        .tint(accent)
        .sheet(isPresented: $showingEpisodes) { episodePicker }
        .sheet(isPresented: $showingDiscussion) {
            LocalDiscussionPanel(store: discussion, filmKey: discussionFilmKey,
                                 episodeKey: discussionEpisodeKey, currentTime: playback.currentTime,
                                 playbackTime: { playback.currentTime }, onSeek: playback.seek)
                .environment(\.colorScheme, .dark)
                .tint(accent)
        }
        .alert("离线下载", isPresented: Binding(
            get: { downloadNotice != nil },
            set: { if !$0 { downloadNotice = nil } }
        )) {
            if let downloadedSource {
                Button("删除离线文件", role: .destructive) {
                    do {
                        try MediaDownloads.remove(downloadedSource)
                        downloadNotice = nil
                    } catch {
                        downloadNotice = error.localizedDescription
                    }
                    self.downloadedSource = nil
                }
            }
            Button("好") { downloadNotice = nil }
        } message: {
            Text(downloadNotice ?? "")
        }
        .onChange(of: playbackRate, perform: playback.setRate)
        .onChange(of: autoContinue) { playback.autoContinue = $0 }
        .onAppear {
            playback.autoContinue = autoContinue
            playback.restore()
            if !didAppear {
                didAppear = true
                if resumeOnAppear, let record, record.seconds > 0, let selection = record.selection(in: film) {
                    play(line: selection.line, episode: selection.episode, startAt: record.seconds)
                }
            }
        }
        .onDisappear {
            exitExpandedPlayer()
            playback.suspend()
        }
    }

    private var playerSurface: some View {
        Color.black
            .overlay {
                if let episodeKey = discussionEpisodeKey {
                    PlaybackView(session: playback, discussion: discussion, episodeKey: episodeKey)
                } else {
                    preview
                }
            }
            .overlay {
                if playback.status == .ready {
                    Color.clear.contentShape(Rectangle())
                        .onTapGesture {
                            if !controlsLocked { controlsVisible.toggle() }
                        }
                        .accessibilityHidden(true)
                }
            }
            .overlay {
                if controlsVisible && !controlsLocked && playback.status == .ready {
                    CenterPlayButton(session: playback, clock: playback.clock)
                }
            }
            .overlay(alignment: .top) {
                if controlsVisible && !controlsLocked { playerTopBar }
            }
            .overlay(alignment: .trailing) {
                if playback.request != nil, controlsVisible || controlsLocked {
                    playerButton(controlsLocked ? "解锁" : "锁定",
                                 icon: controlsLocked ? "lock.fill" : "lock.open") {
                        controlsLocked.toggle()
                        controlsVisible = !controlsLocked
                    }
                    .background(.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 8))
                    .padding(.trailing, 6)
                }
            }
            .overlay(alignment: .bottom) {
                if playback.request != nil, controlsVisible && !controlsLocked,
                   playback.status == .ready || playback.status == .ended {
                    playerBottomBar
                }
            }
            .clipped()
    }

    private var discussionFilmKey: LocalDiscussionKey {
        LocalDiscussionKey(sourceID: catalog.sourceID, filmID: String(film.id))
    }

    private var discussionEpisodeKey: LocalDiscussionKey? {
        guard let request = playback.request else { return nil }
        return LocalDiscussionKey(sourceID: catalog.sourceID, filmID: String(film.id),
                                  episodeID: "\(request.lineName):\(request.episodeIndex):\(request.episode.title)")
    }

    @ViewBuilder
    private var preview: some View {
        if let lineIndex = selectedLine, !lines[lineIndex].episodes.isEmpty {
            let episodeIndex = selectedEpisode(in: lineIndex) ?? 0
            let isResuming = (record?.seconds ?? 0) > 0 && record?.selection(in: film)?.line == lineIndex
            let episodes = lines[lineIndex].episodes
            let title = isResuming ? "继续播放 · \(episodes[episodeIndex].title)" : "播放"
            Button {
                play(line: lineIndex, episode: episodeIndex, startAt: nil)
            } label: {
                PosterView(film: film, aspect: playerAspect)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .overlay {
                        Color.black.opacity(0.44)
                        VStack(spacing: 7) {
                            Image(systemName: "play.circle.fill").font(.system(size: 42))
                            Text(title)
                                .font(.subheadline.weight(.semibold))
                        }
                        .foregroundStyle(.white)
                    }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(title)
            .accessibilityIdentifier("film-play-preview")
        } else {
            EmptyState(icon: "exclamationmark.triangle", title: "视频暂不可播",
                       message: lines.isEmpty ? "暂无可播放的线路。" : "请选择可用线路。")
        }
    }

    private var filmInfo: some View {
        let metadata = [film.year, film.area, film.genre, film.language, film.remarks]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 8) {
                Text(film.title)
                    .font(.system(size: 14, weight: .bold))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("film-detail-title")
                    .accessibilityAddTraits(.isHeader)

                Button { showingDiscussion = true } label: {
                    Text("评论")
                        .font(.system(size: 14))
                        .foregroundStyle(Color.white.opacity(0.6))
                        .frame(minWidth: 44, minHeight: 44)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("film-discussion")
                if playback.request != nil {
                    Button { showingDiscussion = true } label: {
                        Text("发一条弹幕")
                            .font(.system(size: 12))
                            .foregroundStyle(Color.white.opacity(0.75))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 4)
                            .background(Color.white.opacity(0.14), in: Capsule())
                            .frame(minHeight: 44)
                    }
                    .buttonStyle(.plain)
                }

            }

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                let source = selectedLine.map { lines[$0].name }
                let episode = playback.request?.episode.title
                let subtitle = [source, episode].compactMap { $0 } + metadata
                if !subtitle.isEmpty {
                    Text(subtitle.joined(separator: " · "))
                        .font(.system(size: 14))
                        .foregroundStyle(Color.white.opacity(0.75))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                if let summary = film.summary, !summary.isEmpty {
                    Button {
                        withAnimation { showingSummary.toggle() }
                    } label: {
                        Label("简介", systemImage: showingSummary ? "chevron.up" : "chevron.down")
                            .font(.system(size: 12))
                            .frame(minWidth: 44, minHeight: 24)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                }
            }

            if showingSummary, let summary = film.summary {
                Text(summary)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 6)
            }
        }
        .padding(.horizontal, 15)
    }

    private var playerTopBar: some View {
        HStack(spacing: 4) {
            playerButton("返回", icon: "chevron.left") {
                if expandedPlayer { exitExpandedPlayer() } else { dismiss() }
            }
            Spacer(minLength: 0)

            let favorite = history.favorites.contains(film.id)
            playerButton(favorite ? "取消收藏" : "收藏影片", icon: favorite ? "bookmark.fill" : "bookmark") {
                history.toggleFavorite(film.id)
            }
            .foregroundStyle(favorite ? accent : .white)
            .accessibilityIdentifier("film-favorite")

            AirPlayPicker()
                .frame(width: 44, height: 44)
                .accessibilityLabel("投屏")
        }
        .padding(.horizontal, 8)
        .background(.black.opacity(0.45))
    }

    private var playerBottomBar: some View {
        VStack(spacing: 0) {
            PlaybackProgress(session: playback, clock: playback.clock)
                .padding(.horizontal, 12)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 2) {
                    playerButton("上一集", icon: "backward.end.fill") { playback.moveEpisode(by: -1) }
                        .disabled(!(playback.request.map { $0.hasEpisode(at: $0.episodeIndex - 1) } ?? false))

                    PlayPauseButton(session: playback, clock: playback.clock)

                    playerButton("下一集", icon: "forward.end.fill") { playback.moveEpisode(by: 1) }
                        .disabled(!(playback.request.map { $0.hasEpisode(at: $0.episodeIndex + 1) } ?? false))

                    playerButton(discussion.settings.isEnabled ? "关闭弹幕" : "开启弹幕",
                                 icon: discussion.settings.isEnabled ? "captions.bubble.fill" : "captions.bubble") {
                        var settings = discussion.settings
                        settings.isEnabled.toggle()
                        discussion.settings = settings
                    }

                    playerButton(downloading ? "正在下载" : "下载", icon: "arrow.down.to.line") {
                        downloadEpisode()
                    }
                    .disabled(downloading)

                    Menu {
                        Picker("播放倍速", selection: $playbackRate) {
                            ForEach(speeds, id: \.self) { speed in
                                Text(speed.formatted() + "×").tag(speed)
                            }
                        }
                        Toggle("自动连播", isOn: $autoContinue)
                    } label: {
                        Text(playbackRate == 1 ? "倍速" : playbackRate.formatted() + "×")
                            .font(.system(size: 13).monospacedDigit())
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    .accessibilityLabel("倍速")

                    Button("选集") { showingEpisodes = true }
                        .font(.system(size: 13))
                        .frame(minWidth: 44, minHeight: 44)
                        .accessibilityIdentifier("player-episode-picker")

                    if !landscapePlayer {
                        playerButton(expandedPlayer ? "退出全屏" : "全屏",
                                     icon: expandedPlayer ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right") {
                            if expandedPlayer { exitExpandedPlayer() } else { expandedPlayer = true }
                        }
                    }
                    if !expandedPlayer || landscapePlayer {
                        playerButton(landscapePlayer ? "退出横屏" : "横屏全屏",
                                     icon: landscapePlayer ? "iphone" : "iphone.landscape") {
                            if landscapePlayer {
                                exitExpandedPlayer()
                            } else {
                                expandedPlayer = true
                                landscapePlayer = true
                                requestOrientation(.landscape)
                            }
                        }
                    }
                }
                .padding(.horizontal, 8)
            }
            .buttonStyle(.plain)
        }
        .foregroundStyle(.white)
        .background(.black.opacity(0.65))
    }

    private func exitExpandedPlayer() {
        if landscapePlayer { requestOrientation(.portrait) }
        landscapePlayer = false
        expandedPlayer = false
    }

    private func requestOrientation(_ orientation: UIInterfaceOrientationMask) {
        let scene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive && $0.windows.contains(where: \.isKeyWindow) }
        scene?.requestGeometryUpdate(.iOS(interfaceOrientations: orientation))
    }

    private func downloadEpisode() {
        guard let location = playback.request?.episode.location else { return }
        downloadedSource = nil
        switch location {
        case .bundled:
            downloadNotice = "本集已随应用保存，可以离线播放。"
        case .remote(let source):
            if MediaDownloads.downloadedURL(for: source) != nil {
                downloadedSource = source
                downloadNotice = "本集已保存，可以离线播放。"
                return
            }
            downloading = true
            Task {
                defer { downloading = false }
                do {
                    try await MediaDownloads.download(source)
                    downloadNotice = "本集已保存，再次打开该线路时可以离线播放。"
                } catch {
                    downloadNotice = error.localizedDescription
                }
            }
        }
    }

    private func playerButton(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .medium))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }

    private func episodeSection(for lineIndex: Int) -> some View {
        let episodes = lines[lineIndex].episodes
        return VStack(alignment: .leading, spacing: 6) {
            sourceStrip(current: lineIndex)

            HStack {
                Text("剧集")
                    .font(.system(size: 15, weight: .bold))
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if !episodes.isEmpty {
                    Button {
                        showingEpisodes = true
                    } label: {
                        HStack(spacing: 3) {
                            Text("选集")
                            Image(systemName: "chevron.right")
                        }
                        .font(.system(size: 12))
                        .frame(minHeight: 38)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Color(white: 0.6))
                    .accessibilityIdentifier("film-episode-picker")
                }
            }
            .padding(.horizontal, 15)

            if episodes.isEmpty {
                Text("这条线路暂无可播放的剧集。")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 15)
            } else {
                choiceStrip(titles: episodes.map(\.title), current: selectedEpisode(in: lineIndex)) { index in
                    play(line: lineIndex, episode: index, startAt: nil)
                }
            }
        }
    }

    private func sourceStrip(current: Int) -> some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 6) {
                    ForEach(lines.indices, id: \.self) { index in
                        Button { chooseLine(index) } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "play.rectangle")
                                    .font(.system(size: 13))
                                    .frame(width: 20, height: 15)
                                Text(lines[index].name)
                                    .font(.system(size: 12))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(index == current ? accent : .white)
                            .padding(.vertical, 8)
                            .padding(.horizontal, 9)
                            .background(accent.opacity(index == current ? 0.22 : 0.12),
                                        in: RoundedRectangle(cornerRadius: 5))
                            .frame(minHeight: 40)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(index == current ? .isSelected : [])
                        .id(index)
                    }
                }
                .padding(.horizontal, 15)
            }
            .onAppear { proxy.scrollTo(current) }
            .onChange(of: current) { index in
                withAnimation { proxy.scrollTo(index, anchor: .center) }
            }
            .accessibilityLabel("播放线路")
        }
    }

    private func choiceStrip(titles: [String], current: Int?, select: @escaping (Int) -> Void) -> some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 6) {
                    ForEach(titles.indices, id: \.self) { index in
                        choice(titles[index], isSelected: current == index) { select(index) }
                            .accessibilityIdentifier("film-episode-\(index)")
                            .id(index)
                    }
                }
                .padding(.horizontal, 15)
                .padding(.vertical, 2)
            }
            .onAppear {
                if let current { proxy.scrollTo(current) }
            }
            .onChange(of: current) { index in
                if let index { withAnimation { proxy.scrollTo(index, anchor: .center) } }
            }
        }
    }

    private func choice(_ title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 16, weight: isSelected ? .semibold : .regular))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 5)
                .frame(width: 50, height: 50)
                .foregroundStyle(isSelected ? accent : .white)
                .background(accent.opacity(isSelected ? 0.3 : 0.15), in: RoundedRectangle(cornerRadius: 5))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var episodePicker: some View {
        NavigationStack {
            ScrollView {
                if let lineIndex = selectedLine {
                    let episodes = lines[lineIndex].episodes
                    let current = selectedEpisode(in: lineIndex)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 50), spacing: 6)], spacing: 6) {
                        ForEach(episodes.indices, id: \.self) { index in
                            choice(episodes[index].title, isSelected: current == index) {
                                showingEpisodes = false
                                play(line: lineIndex, episode: index, startAt: nil)
                            }
                            .accessibilityIdentifier("film-episode-panel-\(index)")
                        }
                    }
                    .padding()
                }
            }
            .accessibilityIdentifier("film-episode-panel")
            .background(background.ignoresSafeArea())
            .navigationTitle("选集")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { showingEpisodes = false }
                }
            }
        }
        .environment(\.colorScheme, .dark)
        .tint(accent)
        .presentationDetents([.medium, .large])
    }

    private var recommendations: some View {
        let films = catalog.catalog.search("").filter { $0.id != film.id }.prefix(8)
        return Group {
            if !films.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("热门推荐")
                        .font(.headline)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.horizontal, 16)
                    ScrollView(.horizontal, showsIndicators: false) {
                        LazyHStack(alignment: .top, spacing: 10) {
                            ForEach(films) { recommended in
                                NavigationLink {
                                    FilmDetail(film: recommended)
                                } label: {
                                    VStack(alignment: .leading, spacing: 6) {
                                        PosterView(film: recommended, aspect: 0.76)
                                        Text(recommended.title)
                                            .font(.subheadline)
                                            .lineLimit(2)
                                            .multilineTextAlignment(.leading)
                                    }
                                    .frame(width: 104)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                }
            }
        }
    }

    private func selectedEpisode(in lineIndex: Int) -> Int? {
        if let request = playback.request {
            return request.lineIndex == lineIndex ? request.episodeIndex : nil
        }
        guard let saved = record?.selection(in: film), saved.line == lineIndex else { return nil }
        return saved.episode
    }

    private func chooseLine(_ index: Int) {
        guard index != selectedLine else { return }
        chosenLine = index
        guard let request = playback.request else { return }

        let episodes = lines[index].episodes
        guard !episodes.isEmpty else {
            playback.stop()
            return
        }

        let previous = request.episodeIndex
        let match = episodes.indices.contains(previous) && episodes[previous].title == request.episode.title
            ? previous : episodes.firstIndex { $0.title == request.episode.title }
        let position = match != nil && playback.status == .ready ? playback.player.currentTime().seconds : 0
        play(line: index, episode: match ?? min(previous, episodes.count - 1), startAt: position)
    }

    private func play(line lineIndex: Int, episode episodeIndex: Int, startAt: Double?) {
        if let current = playback.request, current.lineIndex == lineIndex, current.episodeIndex == episodeIndex {
            if playback.status == .ended { playback.replay() }
            if case .failed = playback.status { playback.retry() }
            return
        }

        guard let request = PlaybackRequest(film: film, lineIndex: lineIndex, episodeIndex: episodeIndex) else { return }
        chosenLine = lineIndex
        playback.play(request, history: history, rate: playbackRate, startAt: startAt)
    }
}

private struct PlayPauseButton: View {
    @ObservedObject var session: PlaybackSession
    @ObservedObject var clock: PlaybackClock

    var body: some View {
        Button(action: session.togglePlayback) {
            Image(systemName: clock.sample.isPlaying ? "pause.fill" : "play.fill")
                .font(.system(size: 16, weight: .medium))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(clock.sample.isPlaying ? "暂停" : "播放")
        .accessibilityIdentifier("player-play-pause")
    }
}

private struct CenterPlayButton: View {
    let session: PlaybackSession
    @ObservedObject var clock: PlaybackClock

    var body: some View {
        if !clock.sample.isPlaying && !session.isBuffering {
            Button(action: session.togglePlayback) {
                Image(systemName: "play.circle.fill")
                    .font(.system(size: 42))
                    .foregroundStyle(.white)
                    .frame(width: 56, height: 56)
                    .background(.black.opacity(0.45), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("继续播放")
        }
    }
}

private struct PlaybackProgress: View {
    @ObservedObject var session: PlaybackSession
    @ObservedObject var clock: PlaybackClock
    @State private var draft: Double?
    @State private var editing = false

    var body: some View {
        let duration = session.duration
        let seconds = min(draft ?? clock.sample.seconds, duration)
        HStack(spacing: 6) {
            Text(timestamp(seconds))
            Slider(value: Binding(get: { seconds }, set: setProgress),
                   in: 0...max(duration, 1), onEditingChanged: updateEditing)
                .accessibilityLabel("播放进度")
                .disabled(duration == 0)
            Text(timestamp(duration))
        }
        .foregroundStyle(.white)
        .font(.system(size: 10).monospacedDigit())
    }

    private func setProgress(_ value: Double) {
        if editing {
            draft = value
        } else {
            session.seek(to: value)
        }
    }

    private func updateEditing(_ active: Bool) {
        if active {
            editing = true
        } else if editing {
            editing = false
            if let draft {
                session.seek(to: draft)
                self.draft = nil
            }
        }
    }

    private func timestamp(_ value: Double) -> String {
        let seconds = Int(min(max(0, value), Double(Int32.max)))
        return String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }
}
