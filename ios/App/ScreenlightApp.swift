import SwiftUI
import CryptoKit

@main
@MainActor
struct ScreenlightApp: App {
    @StateObject private var store = CatalogStore()

    var body: some Scene {
        WindowGroup {
            CatalogTabs(catalog: store.catalog)
                .environmentObject(store.history)
                .environmentObject(store)
                .id(store.sourceID)
                .tint(Color(red: 0.05, green: 0.42, blue: 0.44))
                .preferredColorScheme(.light)
                .task { store.restore() }
        }
    }
}

@MainActor
final class CatalogStore: ObservableObject {
    private struct Selection {
        let catalog: Catalog
        let sourceID: String
        let history: HistoryStore
        let endpoint: CatalogEndpoint?
    }

    @Published private var current: Selection
    @Published private(set) var configuredEndpoint: CatalogEndpoint?
    @Published private(set) var prefersRemote: Bool
    @Published private(set) var isLoading = false
    @Published private(set) var errorMessage: String?

    private let defaults: UserDefaults
    private let demo: Selection
    private static let addressKey = "screenlight.catalog.address"
    private static let remoteKey = "screenlight.catalog.usesRemote"
    private var historyBySource: [String: HistoryStore] = [:]
    private var request: Task<Void, Never>?
    private var didRestore = false

    var catalog: Catalog { current.catalog }
    var history: HistoryStore { current.history }
    var sourceID: String { current.sourceID }
    var activeHost: String? { current.endpoint?.url.host }

    init(bundle: Bundle = .main, defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let demoCatalog = (try? Catalog.load(from: bundle)) ?? .emptyDemo
        let demoSelection = Selection(catalog: demoCatalog, sourceID: HistoryStorage.demoSourceID,
                                      history: HistoryStore(defaults: defaults), endpoint: nil)
        demo = demoSelection
        current = demoSelection
        configuredEndpoint = defaults.string(forKey: Self.addressKey).flatMap(CatalogEndpoint.init)
        prefersRemote = defaults.bool(forKey: Self.remoteKey)
    }

    func restore() {
        guard !didRestore else { return }
        didRestore = true
        if prefersRemote, let configuredEndpoint {
            load(configuredEndpoint)
        }
    }

    func connect(_ address: String) {
        guard let endpoint = CatalogEndpoint(address) else {
            errorMessage = CatalogLoadError.address.localizedDescription
            return
        }
        load(endpoint)
    }

    func useOffline() {
        request?.cancel()
        request = nil
        isLoading = false
        errorMessage = nil
        prefersRemote = false
        defaults.set(false, forKey: Self.remoteKey)
        current = demo
    }

    private func load(_ endpoint: CatalogEndpoint) {
        request?.cancel()
        errorMessage = nil
        isLoading = true
        request = Task { [weak self] in
            let result: Result<Catalog, Error>
            do {
                result = .success(try await Catalog.load(from: endpoint))
            } catch {
                result = .failure(error)
            }
            guard let self, !Task.isCancelled else { return }
            request = nil
            isLoading = false
            switch result {
            case let .success(catalog):
                activate(catalog, from: endpoint)
            case let .failure(error):
                let message = (error as? CatalogLoadError)?.localizedDescription
                errorMessage = message ?? "无法连接片库，请检查网络和地址后重试。"
            }
        }
    }

    private func activate(_ catalog: Catalog, from endpoint: CatalogEndpoint) {
        let digest = SHA256.hash(data: Data(endpoint.url.absoluteString.utf8))
        let sourceID = digest.map { String(format: "%02x", $0) }.joined()
        let history = historyBySource[sourceID] ?? HistoryStore(sourceID: sourceID, defaults: defaults)
        historyBySource[sourceID] = history
        configuredEndpoint = endpoint
        prefersRemote = true
        defaults.set(endpoint.url.absoluteString, forKey: Self.addressKey)
        defaults.set(true, forKey: Self.remoteKey)
        current = Selection(catalog: catalog, sourceID: sourceID, history: history, endpoint: endpoint)
    }
}

final class HistoryStore: ObservableObject {
    @Published private(set) var records: [WatchRecord]
    @Published private(set) var favorites: [Film.ID]
    private let storage: HistoryStorage
    private var history: WatchHistory

    init(sourceID: String = HistoryStorage.demoSourceID, defaults: UserDefaults = .standard) {
        let storage = HistoryStorage(sourceID: sourceID, defaults: defaults)
        let history = storage.loadHistory()
        self.storage = storage
        self.history = history
        records = history.records
        favorites = storage.loadFavorites()
    }

    func save(_ record: WatchRecord) {
        history.record(record)
        publishHistory()
    }

    func toggleFavorite(_ id: Film.ID) {
        if favorites.contains(id) {
            removeFavorites([id])
        } else {
            favorites.insert(id, at: 0)
            storage.saveFavorites(favorites)
        }
    }

    func removeRecords(_ ids: Set<Film.ID>) {
        history.removeRecords(ids)
        publishHistory()
    }

    func removeFavorites(_ ids: Set<Film.ID>) {
        let remaining = favorites.filter { !ids.contains($0) }
        guard favorites != remaining else { return }
        favorites = remaining
        storage.saveFavorites(remaining)
    }

    private func publishHistory() {
        guard records != history.records else { return }
        records = history.records
        storage.saveHistory(history)
    }
}
