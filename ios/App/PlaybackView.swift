import AVKit
import Combine
import SwiftUI
import UIKit

struct PlaybackRequest {
    let film: Film
    let lineName: String
    let lineIndex: Int
    let episode: Episode
    let episodeIndex: Int
    private let episodes: [Episode]

    init?(film: Film, lineIndex: Int, episodeIndex: Int) {
        guard let lines = film.lines, lines.indices.contains(lineIndex) else { return nil }
        let line = lines[lineIndex]
        let episodes = line.episodes
        guard episodes.indices.contains(episodeIndex) else { return nil }

        self.film = film
        self.lineName = line.name
        self.lineIndex = lineIndex
        self.episode = episodes[episodeIndex]
        self.episodeIndex = episodeIndex
        self.episodes = episodes
    }

    func hasEpisode(at index: Int) -> Bool {
        episodes.indices.contains(index)
    }

    func record(at seconds: Double) -> WatchRecord {
        WatchRecord(id: film.id, lineName: lineName, episodeTitle: episode.title,
                    lineIndex: lineIndex, episodeIndex: episodeIndex, seconds: seconds)
    }
}

final class PlaybackClock: ObservableObject {
    struct Sample: Equatable {
        var seconds: Double = 0
        var seekRevision = 0
        var isPlaying = false
    }

    @Published private(set) var sample = Sample()

    func update(seconds: Double, isPlaying: Bool, didSeek: Bool = false) {
        let revision = sample.seekRevision + (didSeek ? 1 : 0)
        let next = Sample(seconds: seconds.isFinite && seconds >= 0 ? seconds : 0,
                          seekRevision: revision, isPlaying: isPlaying)
        if next != sample { sample = next }
    }
}

final class PlaybackSession: ObservableObject {
    enum Status: Equatable {
        case idle
        case loading
        case ready
        case ended
        case failed(String)
    }

    let player = AVPlayer()
    let clock = PlaybackClock()
    @Published private(set) var request: PlaybackRequest?
    @Published private(set) var status: Status = .idle
    @Published private(set) var isBuffering = false
    var autoContinue = true

    var currentTime: Double { clock.sample.seconds }
    var duration: Double {
        let seconds = player.currentItem?.duration.seconds ?? 0
        return seconds.isFinite && seconds > 0 ? seconds : 0
    }

    func togglePlayback() {
        if status == .ended {
            replay()
        } else if status == .ready {
            if player.timeControlStatus == .paused {
                player.play()
            } else {
                player.pause()
            }
        }
    }

    private var history: HistoryStore?
    private var itemObservers: Set<AnyCancellable> = []
    private var timeObserver: Any?
    private var loadingDeadline: DispatchWorkItem?
    private var resumeSeconds: Double = 0
    private var isSuspended = false
    private var resumeOnReturn = false
    fileprivate var isFullScreen = false

    deinit {
        loadingDeadline?.cancel()
        if let timeObserver { player.removeTimeObserver(timeObserver) }
    }

    func play(_ request: PlaybackRequest, history: HistoryStore, rate: Float,
              startAt seconds: Double? = nil) {
        savePosition()
        releaseItem()
        self.request = request
        self.history = history
        player.defaultRate = rate
        prepare(request, startAt: seconds)
    }

    func moveEpisode(by offset: Int) {
        guard let request, let history,
              let adjacent = PlaybackRequest(film: request.film, lineIndex: request.lineIndex,
                                             episodeIndex: request.episodeIndex + offset)
        else { return }
        play(adjacent, history: history, rate: player.defaultRate, startAt: 0)
    }

    func stop() {
        savePosition()
        releaseItem()
        request = nil
        status = .idle
        resumeOnReturn = false
    }

    func retry() {
        guard let request else { return }
        savePosition()
        releaseItem()
        prepare(request, startAt: resumeSeconds)
    }

    func replay() {
        guard let item = player.currentItem, let request else { return }
        status = .loading
        resumeSeconds = 0
        setDeadline(for: item)
        seekAndPlay(item, request: request, at: 0, seekToBeginning: true)
    }

    func seek(to seconds: Double) {
        guard let item = player.currentItem, seconds.isFinite, status == .ready || status == .ended else { return }
        let duration = item.duration.seconds
        let target = duration.isFinite ? min(max(0, seconds), duration) : max(0, seconds)
        if status == .ended { status = .ready }
        player.seek(to: CMTime(seconds: target, preferredTimescale: 600),
                    toleranceBefore: .zero, toleranceAfter: .zero)
    }

    func setRate(_ rate: Float) {
        player.defaultRate = rate
        if player.timeControlStatus != .paused { player.rate = rate }
    }

    func suspend() {
        guard !isFullScreen, !isSuspended else { return }
        resumeOnReturn = status == .loading || (status == .ready && player.timeControlStatus != .paused)
        savePosition()
        isSuspended = true
        player.pause()
        clearDeadline()
    }

    func restore() {
        isSuspended = false
        guard resumeOnReturn else { return }
        resumeOnReturn = false
        if status == .ready { player.play() }
        if status == .loading, let item = player.currentItem { setDeadline(for: item) }
    }

    private func prepare(_ request: PlaybackRequest, startAt seconds: Double? = nil) {
        resumeSeconds = seconds ?? savedPosition(for: request)
        guard let url = request.episode.location.url(in: .main) else {
            status = .failed("找不到视频文件。")
            return
        }

        let item = AVPlayerItem(url: MediaDownloads.downloadedURL(for: url) ?? url)
        status = .loading
        player.replaceCurrentItem(with: item)
        clock.update(seconds: 0, isPlaying: false, didSeek: true)
        setDeadline(for: item)
        item.publisher(for: \.status)
            .receive(on: DispatchQueue.main)
            .sink { [weak self, weak item] state in
                guard let self, let item, item === self.player.currentItem else { return }
                switch state {
                case .readyToPlay:
                    guard self.status == .loading else { return }
                    self.seekAndPlay(item, request: request, at: self.resumeSeconds)
                case .failed:
                    self.fail("无法加载视频，请重试或切换线路。")
                default:
                    break
                }
            }
            .store(in: &itemObservers)

        NotificationCenter.default.publisher(for: AVPlayerItem.didPlayToEndTimeNotification, object: item)
            .receive(on: DispatchQueue.main)
            .sink { [weak self, weak item] _ in
                guard let self, let item, item === self.player.currentItem, self.status == .ready else { return }
                self.status = .ended
                self.resumeSeconds = 0
                self.clearDeadline()
                guard !self.isSuspended else { return }
                self.history?.save(request.record(at: 0))
                if self.autoContinue { self.moveEpisode(by: 1) }
            }
            .store(in: &itemObservers)

        NotificationCenter.default.publisher(for: AVPlayerItem.failedToPlayToEndTimeNotification, object: item)
            .receive(on: DispatchQueue.main)
            .sink { [weak self, weak item] _ in
                guard let self, let item, item === self.player.currentItem else { return }
                self.fail("视频播放中断，请重试或切换线路。")
            }
            .store(in: &itemObservers)

        NotificationCenter.default.publisher(for: AVPlayerItem.timeJumpedNotification, object: item)
            .receive(on: DispatchQueue.main)
            .sink { [weak self, weak item] _ in
                guard let self, let item, item === self.player.currentItem else { return }
                let time = self.player.currentTime()
                self.clock.update(seconds: time.seconds, isPlaying: self.player.timeControlStatus == .playing,
                                  didSeek: true)
                self.savePosition(time, allowZero: true)
            }
            .store(in: &itemObservers)

        player.publisher(for: \.timeControlStatus)
            .receive(on: DispatchQueue.main)
            .sink { [weak self, weak item] state in
                guard let self, let item, item === self.player.currentItem else { return }
                self.clock.update(seconds: self.player.currentTime().seconds, isPlaying: state == .playing)
                guard self.status == .ready, !self.isSuspended else { return }
                self.isBuffering = state == .waitingToPlayAtSpecifiedRate
                if self.isBuffering {
                    self.setDeadline(for: item)
                } else {
                    self.clearDeadline()
                }
            }
            .store(in: &itemObservers)

        timeObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.25, preferredTimescale: 600), queue: .main
        ) { [weak self, weak item] time in
            guard let self, let item, item === self.player.currentItem else { return }
            if self.status == .ended, self.player.currentTime().seconds < item.duration.seconds - 0.5 {
                self.status = .ready
            }
            self.clock.update(seconds: time.seconds, isPlaying: self.player.timeControlStatus == .playing)
            if abs(time.seconds - self.resumeSeconds) >= 1 {
                self.savePosition(time)
            }
        }
    }

    private func savedPosition(for request: PlaybackRequest) -> Double {
        guard let record = history?.records.first(where: { $0.id == request.film.id }),
              let selection = record.selection(in: request.film),
              selection.line == request.lineIndex, selection.episode == request.episodeIndex
        else { return 0 }
        return record.seconds
    }

    private func seekAndPlay(_ item: AVPlayerItem, request: PlaybackRequest, at position: Double,
                             seekToBeginning: Bool = false) {
        let duration = item.duration.seconds
        let seconds = position.isFinite && position > 0 && (!duration.isFinite || position < duration) ? position : 0
        guard seconds > 0 || seekToBeginning else {
            beginPlayback(request, at: 0)
            return
        }

        let time = CMTime(seconds: seconds, preferredTimescale: 600)
        player.seek(to: time, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self, weak item] completed in
            DispatchQueue.main.async {
                guard let self, let item, self.player.currentItem === item, self.status == .loading else { return }
                guard completed else {
                    self.fail("无法定位播放进度，请重试或切换线路。")
                    return
                }
                self.beginPlayback(request, at: seconds)
            }
        }
    }

    private func beginPlayback(_ request: PlaybackRequest, at seconds: Double) {
        clearDeadline()
        status = .ready
        guard !isSuspended else { return }
        resumeSeconds = seconds
        clock.update(seconds: seconds, isPlaying: false)
        history?.save(request.record(at: seconds))
        player.play()
    }

    private func savePosition(_ time: CMTime? = nil, allowZero: Bool = false) {
        guard !isSuspended, status == .ready, let request, let item = player.currentItem else { return }
        let seconds = (time ?? player.currentTime()).seconds
        guard seconds.isFinite, seconds > 0 || (allowZero && seconds == 0) else { return }
        let duration = item.duration.seconds
        if duration.isFinite, seconds >= duration { return }
        resumeSeconds = seconds
        history?.save(request.record(at: seconds))
    }

    private func fail(_ message: String) {
        savePosition()
        player.pause()
        clearDeadline()
        status = .failed(message)
    }

    private func releaseItem() {
        player.pause()
        clearDeadline()
        itemObservers.removeAll()
        if let timeObserver {
            player.removeTimeObserver(timeObserver)
            self.timeObserver = nil
        }
        player.currentItem?.cancelPendingSeeks()
        player.replaceCurrentItem(with: nil)
        clock.update(seconds: 0, isPlaying: false, didSeek: true)
    }

    private func setDeadline(for item: AVPlayerItem) {
        loadingDeadline?.cancel()
        let deadline = DispatchWorkItem { [weak self, weak item] in
            guard let self, let item, item === self.player.currentItem, !self.isSuspended,
                  self.status == .loading || self.player.timeControlStatus == .waitingToPlayAtSpecifiedRate
            else { return }
            self.fail("视频加载超时，请重试或切换线路。")
        }
        loadingDeadline = deadline
        DispatchQueue.main.asyncAfter(deadline: .now() + 20, execute: deadline)
    }

    private func clearDeadline() {
        loadingDeadline?.cancel()
        loadingDeadline = nil
        isBuffering = false
    }
}

struct PlaybackView: View {
    @ObservedObject var session: PlaybackSession
    let discussion: LocalDiscussionStore
    let episodeKey: LocalDiscussionKey

    var body: some View {
        NativePlayer(session: session, overlay: DanmakuPlayerOverlay(clock: session.clock, store: discussion,
                                                                    key: episodeKey, player: session.player))
            .overlay {
                switch session.status {
                case .idle:
                    EmptyView()
                case .ready:
                    if session.isBuffering {
                        ProgressView()
                            .padding(12)
                            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8))
                            .allowsHitTesting(false)
                    }
                case .loading:
                    ProgressView("正在加载视频")
                        .padding(12)
                        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 10))
                        .allowsHitTesting(false)
                case .ended:
                    Button(action: session.replay) {
                        Label("重播", systemImage: "arrow.counterclockwise")
                    }
                    .buttonStyle(.borderedProminent)
                case let .failed(message):
                    Color.black.overlay {
                        VStack(spacing: 8) {
                            Text("播放失败").font(.headline)
                            Text(message).font(.subheadline).foregroundStyle(.secondary)
                            Button("重试", action: session.retry)
                                .buttonStyle(.borderedProminent)
                        }
                        .multilineTextAlignment(.center)
                        .padding()
                    }
                }
            }
    }
}

private struct DanmakuPlayerOverlay: View {
    @ObservedObject var clock: PlaybackClock
    let store: LocalDiscussionStore
    let key: LocalDiscussionKey
    let player: AVPlayer

    var body: some View {
        let sample = clock.sample
        LocalDanmakuOverlay(store: store, key: key, currentTime: sample.seconds,
                            seekRevision: sample.seekRevision, isPlaying: sample.isPlaying,
                            playbackTime: { player.currentTime().seconds })
            .id(key)
            .allowsHitTesting(false)
    }
}

private struct NativePlayer<Overlay: View>: UIViewControllerRepresentable {
    let session: PlaybackSession
    let overlay: Overlay

    func makeCoordinator() -> Coordinator {
        Coordinator(session: session, overlay: overlay)
    }

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let controller = AVPlayerViewController()
        controller.player = session.player
        controller.showsPlaybackControls = false
        controller.delegate = context.coordinator
        controller.loadViewIfNeeded()
        if let content = controller.contentOverlayView {
            let host = context.coordinator.host
            controller.addChild(host)
            host.view.backgroundColor = .clear
            host.view.isUserInteractionEnabled = false
            host.view.translatesAutoresizingMaskIntoConstraints = false
            content.addSubview(host.view)
            NSLayoutConstraint.activate([
                host.view.leadingAnchor.constraint(equalTo: content.leadingAnchor),
                host.view.topAnchor.constraint(equalTo: content.topAnchor),
                host.view.trailingAnchor.constraint(equalTo: content.trailingAnchor),
                host.view.bottomAnchor.constraint(equalTo: content.bottomAnchor)
            ])
            host.didMove(toParent: controller)
        }
        return controller
    }

    func updateUIViewController(_ controller: AVPlayerViewController, context: Context) {
        context.coordinator.host.rootView = overlay
    }

    final class Coordinator: NSObject, AVPlayerViewControllerDelegate {
        private weak var session: PlaybackSession?
        let host: UIHostingController<Overlay>

        init(session: PlaybackSession, overlay: Overlay) {
            self.session = session
            self.host = UIHostingController(rootView: overlay)
        }

        func playerViewController(_ playerViewController: AVPlayerViewController,
                                  willBeginFullScreenPresentationWithAnimationCoordinator coordinator: UIViewControllerTransitionCoordinator) {
            session?.isFullScreen = true
            coordinator.animate(alongsideTransition: nil) { [weak session] context in
                session?.isFullScreen = !context.isCancelled
            }
        }

        func playerViewController(_ playerViewController: AVPlayerViewController,
                                  willEndFullScreenPresentationWithAnimationCoordinator coordinator: UIViewControllerTransitionCoordinator) {
            coordinator.animate(alongsideTransition: nil) { [weak session] context in
                session?.isFullScreen = context.isCancelled
            }
        }
    }
}

struct AirPlayPicker: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let picker = AVRoutePickerView()
        picker.prioritizesVideoDevices = true
        picker.tintColor = .white
        picker.activeTintColor = UIColor(red: 244.0 / 255.0, green: 112.0 / 255.0, blue: 68.0 / 255.0, alpha: 1)
        return picker
    }

    func updateUIView(_ picker: AVRoutePickerView, context: Context) {}
}
