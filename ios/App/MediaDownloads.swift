import CryptoKit
import Foundation

enum MediaDownloads {
    enum DownloadError: LocalizedError {
        case unsupported, invalidResponse

        var errorDescription: String? {
            switch self {
            case .unsupported: return "这个入口支持直接视频文件，当前线路无法离线保存。"
            case .invalidResponse: return "服务器没有返回可保存的视频文件。"
            }
        }
    }

    private static let fileTypes = Set(["mp4", "mov", "m4v"])

    static func downloadedURL(for source: URL) -> URL? {
        guard let destination = destination(for: source),
              FileManager.default.fileExists(atPath: destination.path) else { return nil }
        return destination
    }

    static func remove(_ source: URL) throws {
        if let file = downloadedURL(for: source) {
            try FileManager.default.removeItem(at: file)
        }
    }

    static func download(_ source: URL) async throws {
        guard let destination = destination(for: source) else { throw DownloadError.unsupported }
        guard downloadedURL(for: source) == nil else { return }
        let (temporaryFile, response) = try await URLSession.shared.download(from: source)
        let fileSize = (try? temporaryFile.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
        guard let http = response as? HTTPURLResponse, http.statusCode == 200,
              http.url?.scheme?.lowercased() == "https",
              http.mimeType?.hasPrefix("video/") == true || http.mimeType == "application/octet-stream",
              fileSize > 0
        else { throw DownloadError.invalidResponse }

        try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        if !FileManager.default.fileExists(atPath: destination.path) {
            try FileManager.default.moveItem(at: temporaryFile, to: destination)
            var directory = destination.deletingLastPathComponent()
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try? directory.setResourceValues(values)
        }
    }

    private static func destination(for url: URL) -> URL? {
        let extensionName = url.pathExtension.lowercased()
        guard url.scheme?.lowercased() == "https", fileTypes.contains(extensionName),
              let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        else { return nil }
        let name = SHA256.hash(data: Data(url.absoluteString.utf8))
            .map { String(format: "%02x", $0) }.joined()
        return support.appendingPathComponent("OfflineVideos", isDirectory: true)
            .appendingPathComponent(name).appendingPathExtension(extensionName)
    }
}
