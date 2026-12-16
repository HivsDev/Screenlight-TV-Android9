import Foundation

struct LocalDiscussionKey: Codable, Hashable {
    let sourceID: String
    let filmID: String
    var episodeID: String? = nil

    var characterLimit: Int { episodeID == nil ? 300 : 80 }

    func normalizedText(_ draft: String) -> String? {
        let text = episodeID == nil
            ? draft.trimmingCharacters(in: .whitespacesAndNewlines)
            : draft.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return (1...characterLimit).contains(text.count) ? text : nil
    }
}

struct LocalDiscussionEntry: Codable, Identifiable, Equatable {
    let id: UUID
    let text: String
    let createdAt: Date
    let seconds: Double?
}

struct LocalDanmakuSettings: Codable, Equatable {
    enum Area: Double, CaseIterable, Identifiable, Codable {
        case quarter = 0.25
        case half = 0.5
        case full = 1

        var id: Self { self }
    }

    enum Speed: Double, CaseIterable, Identifiable, Codable {
        case slow = 10
        case normal = 7
        case fast = 4.5

        var id: Self { self }
    }

    var isEnabled = true
    var opacity = 0.85
    var area = Area.quarter
    var speed = Speed.normal
}

struct LocalDiscussionLibrary: Codable {
    private var content: [LocalDiscussionKey: [LocalDiscussionEntry]] = [:]
    var settings = LocalDanmakuSettings()

    var isEmpty: Bool { content.isEmpty }

    subscript(key: LocalDiscussionKey) -> [LocalDiscussionEntry] { content[key] ?? [] }

    @discardableResult
    mutating func add(_ draft: String, to key: LocalDiscussionKey,
                      at seconds: Double? = nil) -> Bool {
        guard let text = key.normalizedText(draft) else { return false }
        if key.episodeID != nil {
            guard let seconds, seconds.isFinite, seconds >= 0 else { return false }
        }
        let entry = LocalDiscussionEntry(id: UUID(), text: text, createdAt: Date(),
                                         seconds: key.episodeID == nil ? nil : seconds)
        content[key, default: []].append(entry)
        if seconds != nil, key.episodeID != nil {
            content[key]?.sort { ($0.seconds ?? 0) < ($1.seconds ?? 0) }
        }
        return true
    }

    mutating func remove(_ id: UUID, from key: LocalDiscussionKey) {
        content[key]?.removeAll { $0.id == id }
        if content[key]?.isEmpty == true { content.removeValue(forKey: key) }
    }

    mutating func clear(_ key: LocalDiscussionKey) {
        content.removeValue(forKey: key)
    }

    mutating func clearAll() {
        content.removeAll()
    }

    private static let storageKey = "screenlight.localDiscussion.v1"

    static func load(from defaults: UserDefaults) -> Self {
        guard let data = defaults.data(forKey: storageKey),
              let library = try? JSONDecoder().decode(Self.self, from: data) else { return Self() }
        return library
    }

    func save(to defaults: UserDefaults) {
        if let data = try? JSONEncoder().encode(self) {
            defaults.set(data, forKey: Self.storageKey)
        }
    }
}

struct LocalDanmakuWindow {
    private(set) var latestTime = 0.0
    private var followingTime = 0.0
    private var seekRevision: Int?

    mutating func observe(time: Double, seekRevision: Int) {
        guard time.isFinite, time >= 0 else { return }
        if self.seekRevision != seekRevision || time < latestTime - 0.05 || time > latestTime + 2 {
            followingTime = max(0, time - 0.03)
        }
        self.seekRevision = seekRevision
        latestTime = time
    }

    func visibleIndices(in entries: [LocalDiscussionEntry], at time: Double,
                        lookBack: Double) -> Range<Int> {
        guard time.isFinite, time >= followingTime, time <= latestTime + 2 else { return 0..<0 }
        let start = max(followingTime, time - lookBack)
        return boundary(in: entries, since: start, inclusive: true)
            ..< boundary(in: entries, since: time, inclusive: false)
    }

    private func boundary(in entries: [LocalDiscussionEntry], since time: Double,
                          inclusive: Bool) -> Int {
        var start = 0
        var end = entries.count
        while start < end {
            let middle = (start + end) / 2
            let seconds = entries[middle].seconds ?? 0
            if seconds < time || (!inclusive && seconds == time) {
                start = middle + 1
            } else {
                end = middle
            }
        }
        return start
    }
}
