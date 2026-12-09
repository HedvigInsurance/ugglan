import Foundation
import Testing

@testable import YearInReviewCore

/// Top level: it only touches its own temporary directory, nothing shared
struct StoryVideoCacheTests {
    private let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString, isDirectory: true)
    private let maxAge: TimeInterval = 60

    /// The download writes the URL's file name as the file's contents, so a test can tell which video a file holds
    private func makeCache(statusCode: Int = 200) -> StoryVideoCache {
        StoryVideoCache(directory: directory, maxAge: maxAge) { url in
            let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try Data(url.lastPathComponent.utf8).write(to: file)
            guard
                let response = HTTPURLResponse(url: url, statusCode: statusCode, httpVersion: nil, headerFields: nil)
            else { throw URLError(.badServerResponse) }
            return (file, response)
        }
    }

    private func removeDirectory() {
        try? FileManager.default.removeItem(at: directory)
    }

    @Test
    func storeDownloadsTheVideoAndKeepsItsFile() async throws {
        defer { removeDirectory() }
        let url = try #require(URL(string: "https://hedvig.com/videos/story.mov"))
        let cache = makeCache()
        #expect(cache.cachedUrl(for: url) == nil)

        let file = try #require(await cache.store(url))

        #expect(file.pathExtension == "mov", "the extension is kept so the format is recognised")
        #expect(try String(contentsOf: file, encoding: .utf8) == "story.mov")
        #expect(cache.cachedUrl(for: url) == file)
        #expect(await cache.store(url) == file, "a cached video isn't downloaded again")
    }

    @Test
    func storeKeepsNothingFromAFailedDownload() async throws {
        defer { removeDirectory() }
        let url = try #require(URL(string: "https://hedvig.com/videos/story.mov"))
        let cache = makeCache(statusCode: 404)

        #expect(await cache.store(url) == nil)
        #expect(cache.cachedUrl(for: url) == nil)
    }

    @Test
    func removeExpiredDropsOnlyVideosOlderThanTheMaxAge() async throws {
        defer { removeDirectory() }
        let fresh = try #require(URL(string: "https://hedvig.com/videos/fresh.mov"))
        let stale = try #require(URL(string: "https://hedvig.com/videos/stale.mov"))
        let cache = makeCache()
        _ = await cache.store(fresh)
        let staleFile = try #require(await cache.store(stale))
        try FileManager.default.setAttributes(
            [.modificationDate: Date().addingTimeInterval(-maxAge * 2)],
            ofItemAtPath: staleFile.path
        )

        cache.removeExpired()

        #expect(cache.cachedUrl(for: fresh) != nil)
        #expect(cache.cachedUrl(for: stale) == nil)
    }
}
