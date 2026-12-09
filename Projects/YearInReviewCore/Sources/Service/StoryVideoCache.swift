import CryptoKit
import Foundation

/// Keeps story videos on disk, so a video downloaded once plays from its file afterwards. The stories screen fills
/// it when it opens. The files live in the caches directory, which the system may purge, so a missing file only
/// means the video streams again. iOS has no file expiry of its own, so `removeExpired()` drops files older than
/// `maxAge`.
public actor StoryVideoCache {
    /// Fetches a URL into a temporary file, like `URLSession.download(from:)`
    public typealias Downloader = @Sendable (URL) async throws -> (URL, URLResponse)

    public static let shared = StoryVideoCache()
    /// How long a downloaded video stays on disk
    public static let defaultMaxAge: TimeInterval = 14 * 24 * 60 * 60

    private let directory: URL
    private let maxAge: TimeInterval
    private let download: Downloader
    /// Downloads in flight, so a video wanted twice at once is fetched once
    private var downloads: [URL: Task<URL?, Never>] = [:]

    public init(
        directory: URL = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("YearInReviewVideos", isDirectory: true),
        maxAge: TimeInterval = StoryVideoCache.defaultMaxAge,
        download: @escaping Downloader = { try await URLSession.shared.download(from: $0) }
    ) {
        self.directory = directory
        self.maxAge = maxAge
        self.download = download
    }

    /// The video's file, once it has been downloaded
    public nonisolated func cachedUrl(for url: URL) -> URL? {
        let file = fileUrl(for: url)
        return FileManager.default.fileExists(atPath: file.path) ? file : nil
    }

    /// Downloads the video unless it is on disk already, and returns its file; nil when the download failed. A
    /// download already running for the video is awaited instead of started again
    public func store(_ url: URL) async -> URL? {
        if let cached = cachedUrl(for: url) { return cached }
        if let inFlight = downloads[url] { return await inFlight.value }
        let task = Task { await fetch(url) }
        downloads[url] = task
        let file = await task.value
        downloads[url] = nil
        return file
    }

    /// Removes the videos downloaded more than `maxAge` ago, so last year's don't stay on disk
    public nonisolated func removeExpired(now: Date = Date()) {
        let files =
            (try? FileManager.default.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: [.contentModificationDateKey]
            )) ?? []
        for file in files {
            let modified = (try? file.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
            guard let modified, now.timeIntervalSince(modified) > maxAge else { continue }
            try? FileManager.default.removeItem(at: file)
        }
    }

    private func fetch(_ url: URL) async -> URL? {
        guard let (temporaryUrl, response) = try? await download(url), response.isSuccess else { return nil }
        let file = fileUrl(for: url)
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try? FileManager.default.removeItem(at: file)
            try FileManager.default.moveItem(at: temporaryUrl, to: file)
        } catch {
            return nil
        }
        return file
    }

    /// Named by a hash of the URL, keeping its extension so AVFoundation recognises the format
    private nonisolated func fileUrl(for url: URL) -> URL {
        let hash = SHA256.hash(data: Data(url.absoluteString.utf8)).map { String(format: "%02x", $0) }.joined()
        let fileExtension = url.pathExtension.isEmpty ? "mp4" : url.pathExtension
        return directory.appendingPathComponent(hash).appendingPathExtension(fileExtension)
    }
}

extension URLResponse {
    /// A 2xx HTTP response, or a response that isn't HTTP at all
    fileprivate var isSuccess: Bool {
        guard let http = self as? HTTPURLResponse else { return true }
        return (200..<300).contains(http.statusCode)
    }
}
