import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

struct Shelf: Decodable {
    let name: String
    let vlist: [Film]
}

struct Film: Decodable, Identifiable {
    let id: Int
    let title: String
    let poster: String?
    let remarks: String?
    let summary: String?
    let lines: [Line]?
    let year: String?
    let area: String?
    let genre: String?
    let language: String?

    init(id: Int, title: String, poster: String?, remarks: String?, summary: String?, lines: [Line]?,
         year: String? = nil, area: String? = nil, genre: String? = nil, language: String? = nil) {
        self.id = id
        self.title = title
        self.poster = poster
        self.remarks = remarks
        self.summary = summary
        self.lines = lines
        self.year = year
        self.area = area
        self.genre = genre
        self.language = language
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let id: Int
        if let number = try? values.decode(Int.self, forKey: .id) {
            id = number
        } else {
            let text = try values.decode(String.self, forKey: .id)
            guard let number = Int(text.trimmingCharacters(in: .whitespacesAndNewlines)) else {
                throw DecodingError.dataCorruptedError(forKey: .id, in: values,
                                                       debugDescription: "Expected an integer film ID.")
            }
            id = number
        }

        func text(_ key: CodingKeys) -> String? {
            guard let value = try? values.decode(String.self, forKey: key) else { return nil }
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }

        let year = text(.year) ?? (try? values.decode(Int.self, forKey: .year)).map(String.init)
        self.init(id: id,
                  title: try values.decode(String.self, forKey: .title),
                  poster: try values.decodeIfPresent(String.self, forKey: .poster),
                  remarks: try values.decodeIfPresent(String.self, forKey: .remarks),
                  summary: try values.decodeIfPresent(String.self, forKey: .summary),
                  lines: try values.decodeIfPresent([Line].self, forKey: .lines),
                  year: year, area: text(.area),
                  genre: text(.genre) ?? text(.classification) ?? text(.typeName),
                  language: text(.language) ?? text(.languageAlias))
    }

    var posterURL: URL? {
        guard let poster, case let .remote(url)? = MediaLocation(poster) else { return nil }
        return url
    }

    enum CodingKeys: String, CodingKey {
        case id = "vod_id"
        case title = "vod_name"
        case poster = "vod_pic"
        case remarks = "vod_remarks"
        case summary = "vod_blurb"
        case lines = "vod_url_with_player"
        case year = "vod_year"
        case area = "vod_area"
        case genre = "vod_genre"
        case classification = "vod_class"
        case typeName = "type_name"
        case language = "vod_lang"
        case languageAlias = "vod_language"
    }
}

struct Line: Decodable {
    let name: String
    let url: String
    let episodes: [Episode]

    private enum CodingKeys: String, CodingKey {
        case name, url
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(name: try values.decode(String.self, forKey: .name),
                  url: try values.decode(String.self, forKey: .url))
    }

    init(name: String, url: String) {
        self.name = name
        self.url = url
        episodes = url.split(separator: "#").compactMap { entry in
            let source = entry.trimmingCharacters(in: .whitespacesAndNewlines)
            if let location = MediaLocation(source) {
                return Episode(title: "正片", location: location)
            }
            let fields = source.split(separator: "$", maxSplits: 1, omittingEmptySubsequences: false)
            guard fields.count == 2,
                  let location = MediaLocation(fields[1].trimmingCharacters(in: .whitespacesAndNewlines))
            else { return nil }
            let title = fields[0].trimmingCharacters(in: .whitespacesAndNewlines)
            return Episode(title: title.isEmpty ? "正片" : title, location: location)
        }
    }

    func forRemoteCatalog() -> Line? {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        var seen = Set<Episode>()
        let playable = episodes.filter { episode in
            guard case .remote = episode.location else { return false }
            return seen.insert(episode).inserted
        }
        guard !name.isEmpty, !playable.isEmpty else { return nil }
        return Line(name: name, url: url, episodes: playable)
    }

    private init(name: String, url: String, episodes: [Episode]) {
        self.name = name
        self.url = url
        self.episodes = episodes
    }
}

struct Episode: Hashable {
    let title: String
    let location: MediaLocation
}

enum MediaLocation: Hashable {
    case bundled(String)
    case remote(URL)

    init?(_ source: String) {
        let bundlePrefix = "bundle://"
        if source.hasPrefix(bundlePrefix) {
            let filename = String(source.dropFirst(bundlePrefix.count))
            guard filename.range(of: #"\A[A-Za-z0-9_-]+\.mp4\z"#, options: .regularExpression) != nil
            else { return nil }
            self = .bundled(filename)
            return
        }
        guard let url = httpsURL(source) else { return nil }
        self = .remote(url)
    }

    func url(in bundle: Bundle) -> URL? {
        switch self {
        case let .bundled(filename):
            return bundle.url(forResource: filename, withExtension: nil)
        case let .remote(url):
            return url
        }
    }
}

private func httpsURL(_ address: String) -> URL? {
    guard !address.contains(where: \.isWhitespace),
          let components = URLComponents(string: address),
          components.scheme?.lowercased() == "https",
          let host = components.host, !host.isEmpty,
          components.user == nil, components.password == nil,
          !address.contains("\\")
    else { return nil }
    return components.url
}

struct CatalogEndpoint: Equatable {
    let url: URL

    init?(_ address: String) {
        let trimmed = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = httpsURL(trimmed),
              var components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              components.fragment == nil else { return nil }
        components.scheme = "https"
        components.host = components.host?.lowercased()
        if components.port == 443 { components.port = nil }
        if components.path.isEmpty { components.path = "/" }
        guard let normalizedURL = components.url else { return nil }
        self.url = normalizedURL
    }
}

enum CatalogLoadError: LocalizedError {
    case address, response, invalidData, emptyCatalog

    var errorDescription: String? {
        switch self {
        case .address: return "请输入有效的 HTTPS 片库地址。"
        case .response: return "片库服务器未返回可用内容。"
        case .invalidData: return "片库格式有误，请检查 JSON 数据。"
        case .emptyCatalog: return "片库中没有包含 HTTPS 播放地址的影片。"
        }
    }
}

private final class CatalogRedirectDelegate: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        guard let url = request.url, CatalogEndpoint(url.absoluteString) != nil else {
            completionHandler(nil)
            return
        }
        completionHandler(request)
    }
}

struct Catalog: Decodable {
    let data: [Shelf]
    let isDemo: Bool

    static let emptyDemo = Catalog(data: [], isDemo: true)

    private enum CodingKeys: String, CodingKey {
        case data
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(data: try values.decode([Shelf].self, forKey: .data))
    }

    init(data: [Shelf], isDemo: Bool = false) {
        self.data = data
        self.isDemo = isDemo
    }

    static func load(from bundle: Bundle) throws -> Catalog {
        guard let url = bundle.url(forResource: "demo", withExtension: "json") else {
            throw CocoaError(.fileNoSuchFile)
        }
        let decoded = try JSONDecoder().decode(Catalog.self, from: Data(contentsOf: url))
        return Catalog(data: decoded.data, isDemo: true)
    }

    static func load(from endpoint: CatalogEndpoint) async throws -> Catalog {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 15
        configuration.timeoutIntervalForResource = 30
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.httpShouldSetCookies = false
        configuration.urlCredentialStorage = nil
        let session = URLSession(configuration: configuration, delegate: CatalogRedirectDelegate(), delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        var request = URLRequest(url: endpoint.url)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              let url = http.url, CatalogEndpoint(url.absoluteString) != nil else {
            throw CatalogLoadError.response
        }
        return try decodeRemote(data)
    }

    static func decodeRemote(_ data: Data) throws -> Catalog {
        guard let decoded = try? JSONDecoder().decode(Catalog.self, from: data) else {
            throw CatalogLoadError.invalidData
        }

        var seen = Set<Film.ID>()
        let shelves = decoded.data.compactMap { shelf -> Shelf? in
            let name = shelf.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { return nil }
            let films = shelf.vlist.compactMap { film -> Film? in
                let title = film.title.trimmingCharacters(in: .whitespacesAndNewlines)
                guard film.id > 0, !title.isEmpty, !seen.contains(film.id) else { return nil }
                var lines: [Line] = []
                for candidate in film.lines ?? [] {
                    guard let line = candidate.forRemoteCatalog(),
                          !lines.contains(where: { $0.name == line.name && $0.episodes == line.episodes })
                    else { continue }
                    lines.append(line)
                }
                guard !lines.isEmpty else { return nil }
                seen.insert(film.id)
                return Film(id: film.id, title: title, poster: film.posterURL?.absoluteString,
                            remarks: film.remarks, summary: film.summary, lines: lines,
                            year: film.year, area: film.area, genre: film.genre, language: film.language)
            }
            guard !films.isEmpty else { return nil }
            return Shelf(name: name, vlist: films)
        }
        guard !shelves.isEmpty else { throw CatalogLoadError.emptyCatalog }
        return Catalog(data: shelves)
    }

    func search(_ query: String) -> [Film] {
        var seen = Set<Int>()
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return data.flatMap(\.vlist).filter { film in
            (term.isEmpty || film.title.localizedCaseInsensitiveContains(term)) &&
                seen.insert(film.id).inserted
        }
    }
}
