import Foundation

func expect(_ condition: @autoclosure () throws -> Bool,
            _ message: String,
            line: Int = #line) rethrows {
    guard try condition() else {
        fatalError("Line \(line): \(message)")
    }
}

let app = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let fileManager = FileManager.default
let temporary = fileManager.temporaryDirectory.appendingPathComponent(UUID().uuidString)
let bundleDirectory = temporary.appendingPathComponent("Test.bundle", isDirectory: true)
#if os(macOS)
let bundleInfo = bundleDirectory.appendingPathComponent("Contents", isDirectory: true)
let bundleResources = bundleInfo.appendingPathComponent("Resources", isDirectory: true)
#else
let bundleInfo = bundleDirectory
let bundleResources = bundleDirectory
#endif
try fileManager.createDirectory(at: bundleResources, withIntermediateDirectories: true)
defer { try? fileManager.removeItem(at: temporary) }
let plist = try PropertyListSerialization.data(fromPropertyList: [
    "CFBundleIdentifier": "com.screenlight.tests.fixture",
    "CFBundleName": "Test",
    "CFBundlePackageType": "BNDL"
], format: .xml, options: 0)
try plist.write(to: bundleInfo.appendingPathComponent("Info.plist"))
for source in try fileManager.contentsOfDirectory(at: app, includingPropertiesForKeys: nil)
where source.lastPathComponent == "demo.json" || source.pathExtension == "mp4" {
    try fileManager.copyItem(at: source, to: bundleResources.appendingPathComponent(source.lastPathComponent))
}
let bundle = Bundle(url: bundleDirectory)!
let catalog = try Catalog.load(from: bundle)
expect(catalog.isDemo && catalog.data.count >= 2, "catalog should identify the built-in shelves")
expect(catalog.search("  图样\n").map(\.id).filter { $0 <= 3 } == [1, 3], "search should trim whitespace")
expect(catalog.search("找不到").isEmpty, "search should return no results")
let demoIDs = Set(catalog.search("").map(\.id))
expect(demoIDs.isSuperset(of: [1, 2, 3]) && demoIDs == Set(catalog.data.flatMap(\.vlist).map(\.id)),
       "blank search should return all films including the original demo entries")
let licensedFilms = catalog.search("").filter { [101, 102, 103].contains($0.id) }
expect(licensedFilms.map(\.year) == ["2008", "2010", "2012"], "show the original release years of the open films")
expect(licensedFilms.allSatisfy { $0.area == "荷兰" && $0.genre != nil && $0.language != nil },
       "the open films should include region, genre and language")

let motion = catalog.search("运动").first { $0.id == 1 }!
let collection = catalog.search("合集").first { $0.id == 3 }!
expect(motion.lines?.count == 2, "demo should expose two lines")
expect(collection.lines?.first?.episodes.map(\.title) == ["第 1 集", "第 2 集"], "demo should expose two distinct episodes")

for film in catalog.search("") {
    for line in film.lines ?? [] {
        for episode in line.episodes {
            if case .bundled = episode.location {
                expect(episode.location.url(in: bundle).map { fileManager.fileExists(atPath: $0.path) } == true,
                       "every bundled demo episode should resolve to a video file")
            }
        }
    }
}

let input = Line(name: "mixed", url: "第 1 集$https://media.example/one.mp4#坏地址$http://media.example/two.mp4#https://media.example/$three.mp4#$bundle://demo-motion.mp4#$bundle://../demo-motion.mp4")
expect(input.episodes.map(\.title) == ["第 1 集", "正片", "正片"], "parse HTTPS and bundle links, skip unplayable locations")
expect(MediaLocation("bundle:///demo-motion.mp4") == nil, "reject absolute bundled paths")
expect(MediaLocation("bundle://demo-motion.mp4/") == nil, "reject bundled path separators")
expect(MediaLocation("bundle://%2e%2e.mp4") == nil, "reject percent-encoded bundled paths")
expect(MediaLocation("bundle://demo-motion.mp4\n") == nil, "reject trailing newlines in bundle filenames")
expect(MediaLocation("https:///no-host.mp4") == nil, "reject remote URLs without a host")
expect(MediaLocation("https://name:secret@media.example/video.mp4") == nil, "reject embedded credentials")

let endpoint = CatalogEndpoint(" \nHTTPS://CATALOG.example:443?list=sample ")
expect(endpoint?.url.absoluteString == "https://catalog.example/?list=sample", "normalize the HTTPS source address")
expect(CatalogEndpoint("http://catalog.example/catalog.json") == nil, "reject an HTTP source")
expect(CatalogEndpoint("https://catalog.example/catalog.json#fragment") == nil, "reject a source URL fragment")
expect(CatalogEndpoint("https://name:secret@catalog.example/catalog.json") == nil, "reject source credentials")
expect(CatalogEndpoint("https://catalog.example/cat alog.json") == nil, "reject whitespace inside the address")

let remote = try Catalog.decodeRemote(Data(#"""
{"data":[
    {"name":" First ","vlist":[
        {"vod_id":7,"vod_name":"Invalid duplicate","vod_url_with_player":[{"name":"Local","url":"bundle://demo-motion.mp4"}]},
        {"vod_id":" 7 ","vod_name":" Remote example ","vod_pic":"https://media.example/cover.jpg",
         "vod_year":2014,"vod_area":" Netherlands ","vod_class":" Animation ","type_name":"Film","vod_lang":"English",
         "vod_url_with_player":[
            {"name":" Main ","url":"第 1 集$https://media.example/episode.m3u8#第 1 集$https://media.example/episode.m3u8#本地$bundle://demo-motion.mp4#非加密$http://media.example/episode.mp4"},
            {"name":"Main","url":"第 1 集$https://media.example/episode.m3u8"},
            {"name":"Local","url":"bundle://demo-motion.mp4"}
         ]},
        {"vod_id":8,"vod_name":" ","vod_url_with_player":[{"name":"Main","url":"https://media.example/other.mp4"}]},
        {"vod_id":0,"vod_name":"Invalid ID","vod_url_with_player":[{"name":"Main","url":"https://media.example/other.mp4"}]}
    ]},
    {"name":"Second","vlist":[{"vod_id":7,"vod_name":"Duplicate","vod_url_with_player":[{"name":"Main","url":"https://media.example/other.mp4"}]}]}
]}
"""#.utf8))
expect(!remote.isDemo && remote.data.map(\.name) == ["First"], "retain only usable remote shelves")
expect(remote.search("").map(\.title) == ["Remote example"], "retain the first playable entry for each valid film ID")
let remoteFilm = remote.data[0].vlist[0]
expect(remoteFilm.lines?.map(\.name) == ["Main"], "reject unsafe lines and remove duplicate lines")
expect(remoteFilm.lines?.first?.episodes.map(\.title) == ["第 1 集"], "remove unsafe and duplicate episodes")
expect(remoteFilm.posterURL?.absoluteString == "https://media.example/cover.jpg", "keep HTTPS artwork URLs")
expect(remoteFilm.id == 7 && remoteFilm.year == "2014", "accept a string ID and numeric year")
expect(remoteFilm.area == "Netherlands" && remoteFilm.genre == "Animation" && remoteFilm.language == "English",
       "preserve and trim remote metadata after catalog validation")
let metadata = try JSONDecoder().decode(Catalog.self, from: Data(#"""
{"data":[{"name":"Metadata","vlist":[
    {"vod_id":10,"vod_name":"First","vod_year":" 2020 ","vod_genre":"Comedy","vod_class":"Animation","type_name":"Film","vod_language":" English "},
    {"vod_id":11,"vod_name":"Second","vod_year":null,"vod_area":{},"vod_genre":"   ","type_name":" Drama ","vod_lang":null}
]}]}
"""#.utf8)).search("")
expect(metadata[0].year == "2020" && metadata[0].genre == "Comedy" && metadata[0].language == "English",
       "decode string years and use canonical genres before aliases")
expect(metadata[1].year == nil && metadata[1].area == nil && metadata[1].genre == "Drama" && metadata[1].language == nil,
       "fall back to the type name and tolerate absent or malformed optional metadata")
do {
    _ = try Catalog.decodeRemote(Data(#"{"data":"unexpected"}"#.utf8))
    fatalError("remote catalog should reject a malformed JSON schema")
} catch CatalogLoadError.invalidData {}
do {
    _ = try Catalog.decodeRemote(Data(#"{"data":[{"name":"Empty","vlist":[{"vod_id":1,"vod_name":"No playback"}]}]}"#.utf8))
    fatalError("remote catalog should reject a catalog with no playable films")
} catch CatalogLoadError.emptyCatalog {}
do {
    _ = try Catalog.decodeRemote(Data(#"{"data":[{"name":"Bad ID","vlist":[{"vod_id":"7.5","vod_name":"Invalid"}]}]}"#.utf8))
    fatalError("remote catalog should reject non-integer string IDs")
} catch CatalogLoadError.invalidData {}

let sampleURL = app.deletingLastPathComponent().appendingPathComponent("Examples/catalog.json")
let sample = try Catalog.decodeRemote(Data(contentsOf: sampleURL))
expect(sample.search("").map(\.id) == [101, 102, 103], "the deployable sample should include all three open films")
for film in sample.search("") {
    expect(film.posterURL?.scheme == "https" && film.year != nil && film.lines?.first?.episodes.count == 1,
           "each sample entry should have HTTPS artwork, release metadata, and a single full film")
    for episode in film.lines?.flatMap(\.episodes) ?? [] {
        guard case .remote = episode.location else { fatalError("sample episodes must stream over HTTPS") }
    }
}

let extra = try JSONDecoder().decode(Catalog.self, from: Data(#"""
{"data":[{"name":"A","vlist":[{"vod_id":9,"vod_name":"First Film"}]},
         {"name":"B","vlist":[{"vod_id":9,"vod_name":"FIRST FILM"}]}]}
"""#.utf8))
expect(extra.search(" fIrSt ").map(\.id) == [9], "search should ignore case and deduplicate IDs")

var history = WatchHistory()
let record = WatchRecord(id: collection.id, lineName: "本地线路", episodeTitle: "第 2 集",
                         lineIndex: 0, episodeIndex: 1, seconds: 3.5)
history.record(record)
expect(record.selection(in: collection)?.episode == 1, "restore the saved episode")
expect(record.selection(in: motion) == nil, "avoid returning a position for a different film")

let reordered = Film(id: collection.id, title: collection.title, poster: nil, remarks: nil, summary: nil,
                     lines: [
                         Line(name: "另一条线路", url: "第 2 集$bundle://demo-motion.mp4"),
                         Line(name: "本地线路", url: "第 2 集$bundle://demo-colors.mp4#第 1 集$bundle://demo-motion.mp4")
                     ])
expect(record.selection(in: reordered)?.line == 1 && record.selection(in: reordered)?.episode == 0,
       "restore the saved line and episode by name after they move")
let replaced = Film(id: collection.id, title: collection.title, poster: nil, remarks: nil, summary: nil,
                    lines: [Line(name: "本地线路", url: "第 1 集$bundle://demo-motion.mp4")])
expect(record.selection(in: replaced) == nil, "avoid restoring to an episode that replaced the saved one")
let newer = WatchRecord(id: collection.id, lineName: "本地线路", episodeTitle: "第 1 集",
                        lineIndex: 0, episodeIndex: 0, seconds: 1.25)
history.record(newer)
expect(history.records == [newer], "watch history should retain one record per film")

for id in 4...30 {
    history.record(WatchRecord(id: id, lineName: "A", episodeTitle: "正片", lineIndex: 0, episodeIndex: 0, seconds: 0))
}
expect(history.records.count == 24 && history.records.first?.id == 30,
       "retain the latest 24 films, most recent first")
let restored = try JSONDecoder().decode(WatchHistory.self, from: JSONEncoder().encode(history))
expect(restored == history, "watch history should round-trip through persistence")
history.removeRecords([29, 30, 200])
expect(history.records.count == 22 && history.records.first?.id == 28, "remove only selected watch records")

let defaultsSuite = "com.screenlight.tests.\(UUID().uuidString)"
let isolatedDefaults = UserDefaults(suiteName: defaultsSuite)!
defer { isolatedDefaults.removePersistentDomain(forName: defaultsSuite) }
var demoHistory = WatchHistory()
demoHistory.record(record)
isolatedDefaults.set(try JSONEncoder().encode(demoHistory), forKey: "screenlight.watchHistory")
isolatedDefaults.set([record.id], forKey: "screenlight.favorites")
let demoStorage = HistoryStorage(defaults: isolatedDefaults)
let remoteStorage = HistoryStorage(sourceID: "remote-one", defaults: isolatedDefaults)
expect(demoStorage.loadHistory() == demoHistory && demoStorage.loadFavorites() == [record.id],
       "offline storage should continue to load legacy data")
expect(remoteStorage.loadHistory().records.isEmpty && remoteStorage.loadFavorites().isEmpty,
       "a new source should have independent history and favorites")
var remoteHistory = WatchHistory()
remoteHistory.record(newer)
remoteStorage.saveHistory(remoteHistory)
remoteStorage.saveFavorites([motion.id])
let reopenedRemote = HistoryStorage(sourceID: "remote-one", defaults: isolatedDefaults)
let otherRemote = HistoryStorage(sourceID: "remote-two", defaults: isolatedDefaults)
expect(reopenedRemote.loadHistory() == remoteHistory && reopenedRemote.loadFavorites() == [motion.id],
       "reload saved activity for the same remote source")
expect(demoStorage.loadHistory() == demoHistory && demoStorage.loadFavorites() == [record.id],
       "remote updates must preserve offline data")
expect(otherRemote.loadHistory().records.isEmpty && otherRemote.loadFavorites().isEmpty,
       "remote sources should keep independent activity")

var searches = SearchHistory()
searches.record("  Motion \n")
searches.record("图样")
searches.record("motion")
searches.record("   ")
expect(searches.terms == ["motion", "图样"], "trim searches, ignore blank entries and deduplicate by case")
for index in 1...10 { searches.record("查询 \(index)") }
expect(searches.terms.count == 8 && searches.terms.first == "查询 10", "retain the eight most recent search terms")
let savedSearches = try JSONDecoder().decode(SearchHistory.self, from: JSONEncoder().encode(searches))
expect(savedSearches == searches, "search history should round-trip through persistence")
print("iOS catalog, film metadata, deployable sample, episode, source isolation and history checks passed.")
