import Foundation
import hCore

@testable import YearInReviewCore

@MainActor
struct MockData {
    @discardableResult
    static func createMockYearInReviewClient(
        fetchStories: @escaping FetchStories = { [] }
    ) -> MockYearInReviewClient {
        let client = MockYearInReviewClient(fetchStories: fetchStories)
        Dependencies.shared.add(module: Module { () -> YearInReviewClient in client })
        return client
    }
}

typealias FetchStories = () async throws -> [Story]

class MockYearInReviewClient: YearInReviewClient {
    var events = [Event]()
    var fetchStories: FetchStories
    enum Event {
        case getStories
    }

    init(fetchStories: @escaping FetchStories) {
        self.fetchStories = fetchStories
    }

    func getStories() async throws -> [Story] {
        events.append(.getStories)
        return try await fetchStories()
    }
}
