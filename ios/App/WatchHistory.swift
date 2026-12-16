import Foundation

struct WatchRecord: Codable, Equatable, Identifiable {
    let id: Film.ID
    let lineName: String
    let episodeTitle: String
    let lineIndex: Int
    let episodeIndex: Int
    let seconds: Double

    func selection(in film: Film) -> (line: Int, episode: Int)? {
        guard film.id == id, let lines = film.lines else { return nil }
        guard let line = matchingIndex(in: lines.map(\.name), name: lineName, preferred: lineIndex)
        else { return nil }
        let titles = lines[line].episodes.map(\.title)
        guard let episode = matchingIndex(in: titles, name: episodeTitle, preferred: episodeIndex)
        else { return nil }
        return (line, episode)
    }

    private func matchingIndex(in names: [String], name: String, preferred: Int) -> Int? {
        if names.indices.contains(preferred), names[preferred] == name { return preferred }
        return names.firstIndex(of: name)
    }
}

struct WatchHistory: Codable, Equatable {
    private(set) var records: [WatchRecord] = []

    mutating func record(_ entry: WatchRecord) {
        guard entry.seconds.isFinite, entry.seconds >= 0 else { return }
        records.removeAll { $0.id == entry.id }
        records.insert(entry, at: 0)
        records = Array(records.prefix(24))
    }

    mutating func removeRecords(_ ids: Set<Film.ID>) {
        records.removeAll { ids.contains($0.id) }
    }
}

struct HistoryStorage {
    static let demoSourceID = "demo"

    private let defaults: UserDefaults
    private let historyKey: String
    private let favoritesKey: String

    init(sourceID: String = Self.demoSourceID, defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let suffix = sourceID == Self.demoSourceID ? "" : ".source.\(sourceID)"
        historyKey = "screenlight.watchHistory\(suffix)"
        favoritesKey = "screenlight.favorites\(suffix)"
    }

    func loadHistory() -> WatchHistory {
        guard let data = defaults.data(forKey: historyKey),
              let history = try? JSONDecoder().decode(WatchHistory.self, from: data)
        else { return WatchHistory() }
        return history
    }

    func saveHistory(_ history: WatchHistory) {
        guard let data = try? JSONEncoder().encode(history) else { return }
        defaults.set(data, forKey: historyKey)
    }

    func loadFavorites() -> [Film.ID] {
        defaults.array(forKey: favoritesKey) as? [Film.ID] ?? []
    }

    func saveFavorites(_ favorites: [Film.ID]) {
        defaults.set(favorites, forKey: favoritesKey)
    }
}

struct SearchHistory: Codable, Equatable {
    private(set) var terms: [String] = []

    mutating func record(_ query: String) {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else { return }
        terms.removeAll { $0.caseInsensitiveCompare(term) == .orderedSame }
        terms.insert(term, at: 0)
        terms = Array(terms.prefix(8))
    }
}
