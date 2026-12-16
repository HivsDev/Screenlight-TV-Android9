import AVFoundation
import SwiftUI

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
                    .frame(width: compact ? min(geometry.size.width * 0.57, geometry.size.height * playerAspect) : nil)
                    .frame(height: compact ? nil : 240)

                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        filmInfo
                        playbackControls
                        if let selectedLine { episodeSection(for: selectedLine) }
                        recommendations
                    }
                    .padding(.bottom, 20)
                }
                .frame(maxWidth: .infinity)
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
        .onDisappear(perform: playback.suspend)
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
            .overlay(alignment: .topLeading) {
                Button { dismiss() } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 17, weight: .semibold))
                        .frame(width: 44, height: 44)
                        .background(.black.opacity(0.25))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("返回")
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
                let favorite = history.favorites.contains(film.id)
                Button {
                    history.toggleFavorite(film.id)
                } label: {
                    Image(systemName: favorite ? "bookmark.fill" : "bookmark")
                        .font(.system(size: 14))
                        .frame(width: 34, height: 44)
                }
                .buttonStyle(.plain)
                .foregroundStyle(favorite ? accent : .white)
                .accessibilityLabel(favorite ? "取消收藏" : "收藏影片")
                .accessibilityIdentifier("film-favorite")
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

    private var playbackControls: some View {
        HStack(spacing: 12) {
            if let request = playback.request {
                Button { playback.moveEpisode(by: -1) } label: {
                    Image(systemName: "backward.end.fill")
                        .font(.system(size: 20))
                        .frame(width: 35, height: 36)
                }
                .accessibilityLabel("上一集")
                .disabled(!request.hasEpisode(at: request.episodeIndex - 1))

                Button { playback.moveEpisode(by: 1) } label: {
                    Image(systemName: "forward.end.fill")
                        .font(.system(size: 20))
                        .frame(width: 35, height: 36)
                }
                .accessibilityLabel("下一集")
                .disabled(!request.hasEpisode(at: request.episodeIndex + 1))
            }

            Spacer(minLength: 0)

            AirPlayPicker()
                .frame(width: 38, height: 36)
                .accessibilityLabel("投屏")

            ShareLink(item: film.title) {
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 17))
                    .frame(width: 38, height: 36)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("分享影片")

            Menu {
                Picker("播放倍速", selection: $playbackRate) {
                    ForEach(speeds, id: \.self) { speed in
                        Text(speed.formatted() + "×").tag(speed)
                    }
                }
                Toggle("自动连播", isOn: $autoContinue)
            } label: {
                Text(playbackRate == 1 ? "倍速" : playbackRate.formatted() + "×")
                    .font(.system(size: 12).monospacedDigit())
                    .frame(minWidth: 44, minHeight: 36)
            }
            .accessibilityLabel("播放设置")
            .accessibilityValue(playbackRate.formatted() + "×")
            .buttonStyle(.plain)
        }
        .buttonStyle(.borderless)
        .foregroundStyle(.white)
        .padding(.horizontal, 15)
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
