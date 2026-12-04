import AppStateContainer
import Foundation
import TestDependencies
import Testing
import hCore

@testable import YearInReviewCore

extension YearInReviewDependencySuite {
    @MainActor
    final class YearInReviewStoreTests {
        private weak var sut: MockYearInReviewClient?
        private weak var store: YearInReviewStore?

        init() {
            globalAppStateContainer.clearPersistence()
            Dependencies.shared.add(module: Module { () -> DateService in DateService() })
        }

        // Test bodies are scoped in a do block so their locals are released before this check.
        private func expectStoreAndClientReleased() async {
            Dependencies.shared.remove(for: YearInReviewClient.self)
            await delay(0.0000001)

            #expect(store == nil, "the store must not outlive the test that created it")
            #expect(sut == nil, "the mock client must not outlive its dependency registration")
        }

        @Test
        func fetchStoriesWithFlagOnStoresThem() async {
            do {
                let stories = [Self.makeStory(id: "1"), Self.makeStory(id: "2")]
                let mockClient = MockData.createMockYearInReviewClient(fetchStories: { stories })
                sut = mockClient

                await withStore(flagEnabled: true) { store in
                    await store.fetchStories()

                    #expect(store.stories == stories)
                    #expect(mockClient.events == [.getStories])
                }
            }

            await expectStoreAndClientReleased()
        }

        @Test
        func fetchStoriesWithFlagOffSkipsTheClient() async {
            do {
                let mockClient = MockData.createMockYearInReviewClient(fetchStories: { [Self.makeStory(id: "1")] })
                sut = mockClient

                await withStore(flagEnabled: false) { store in
                    await store.fetchStories()

                    #expect(store.stories == [])
                    #expect(mockClient.events.isEmpty)
                }
            }

            await expectStoreAndClientReleased()
        }

        /// A failed fetch does not touch the stories, so a persisted set survives a network error.
        @Test
        func fetchStoriesFailureLeavesThemUntouched() async {
            do {
                let mockClient = MockData.createMockYearInReviewClient(
                    fetchStories: { throw NetworkError.badRequest(message: nil) }
                )
                sut = mockClient

                await withStore(flagEnabled: true) { store in
                    await store.fetchStories()

                    #expect(store.stories.isEmpty)
                    #expect(mockClient.events == [.getStories])
                }
            }

            await expectStoreAndClientReleased()
        }

        /// Home appearing again must not fetch stories that are already there.
        @Test
        func fetchStoriesDoesNotFetchAgainOnceLoaded() async {
            do {
                let stories = [Self.makeStory(id: "1")]
                let mockClient = MockData.createMockYearInReviewClient(fetchStories: { stories })
                sut = mockClient

                await withStore(flagEnabled: true) { store in
                    await store.fetchStories()
                    await store.fetchStories()

                    #expect(store.stories == stories)
                    #expect(mockClient.events == [.getStories])
                }
            }

            await expectStoreAndClientReleased()
        }

        /// A failed fetch leaves the stories empty, so the next fetch tries again.
        @Test
        func fetchStoriesRetriesAfterAFailure() async {
            do {
                let stories = [Self.makeStory(id: "1")]
                var shouldFail = true
                let mockClient = MockData.createMockYearInReviewClient(fetchStories: {
                    if shouldFail { throw NetworkError.badRequest(message: nil) }
                    return stories
                })
                sut = mockClient

                await withStore(flagEnabled: true) { store in
                    await store.fetchStories()
                    shouldFail = false
                    await store.fetchStories()

                    #expect(store.stories == stories)
                    #expect(mockClient.events == [.getStories, .getStories])
                }
            }

            await expectStoreAndClientReleased()
        }

        /// A deep link arriving while Home's fetch is in flight waits for that fetch instead of starting another
        /// or returning while the stories are still empty.
        @Test
        func fetchStoriesWhileOneIsInFlightAwaitsItInsteadOfStartingAnother() async {
            do {
                let stories = [Self.makeStory(id: "1")]
                let (release, releaser) = AsyncStream<Void>.makeStream()
                let mockClient = MockData.createMockYearInReviewClient(fetchStories: {
                    for await _ in release { break }
                    return stories
                })
                sut = mockClient

                await withStore(flagEnabled: true) { store in
                    let first = Task { await store.fetchStories() }
                    await waitUntil(description: "the first fetch is in flight") {
                        mockClient.events == [.getStories]
                    }

                    var secondHasReturned = false
                    let second = Task {
                        await store.fetchStories()
                        secondHasReturned = true
                    }
                    await delay(0.05)
                    #expect(!secondHasReturned, "the second call waits for the fetch in flight")
                    #expect(mockClient.events == [.getStories], "the second call does not start a fetch of its own")

                    releaser.yield()
                    await second.value
                    #expect(store.stories == stories, "the second call returns with the fetched stories")
                    await first.value
                    #expect(mockClient.events == [.getStories])
                }
            }

            await expectStoreAndClientReleased()
        }

        /// A member who had stories keeps none once the flag is switched off again.
        @Test
        func fetchStoriesWithFlagTurnedOffClearsEarlierOnes() async {
            do {
                let mockClient = MockData.createMockYearInReviewClient(fetchStories: { [Self.makeStory(id: "1")] })
                sut = mockClient

                await withStore(flagEnabled: true) { store in
                    await store.fetchStories()
                    #expect(store.stories.count == 1)

                    Dependencies.featureFlags().data = .allOff(showYearInReview: false)
                    await store.fetchStories()
                    #expect(store.stories == [])
                }
            }

            await expectStoreAndClientReleased()
        }

        /// The store listens to the flag itself: loaded stories go away as soon as it turns off, and arrive once
        /// it turns on, without Home having to fetch again.
        @Test
        func storiesFollowTheFlag() async {
            await recordingErrors {
                let mockFlagsClient = MockFeatureFlagsClient()
                Dependencies.shared.add(module: Module { () -> FeatureFlagsClient in mockFlagsClient })

                try await Dependencies.featureFlags().setup(with: [:])
                mockFlagsClient.send(.allOff(showYearInReview: true))
                await waitUntil(description: "Flag arrives switched on") {
                    Dependencies.featureFlags().showYearInReview
                }

                let stories = [Self.makeStory(id: "1")]
                let mockClient = MockData.createMockYearInReviewClient(fetchStories: { stories })
                sut = mockClient

                let store = YearInReviewStore()
                self.store = store
                await store.fetchStories()
                #expect(store.stories == stories)

                mockFlagsClient.send(.allOff(showYearInReview: false))
                await waitUntil(description: "Stories are removed when the flag turns off") {
                    store.stories == []
                }

                mockFlagsClient.send(.allOff(showYearInReview: true))
                await waitUntil(description: "Stories are fetched again when the flag turns on") {
                    store.stories == stories
                }
                #expect(mockClient.events == [.getStories, .getStories])
            }

            Dependencies.shared.remove(for: FeatureFlagsClient.self)
            await expectStoreAndClientReleased()
        }

        /// The stories are localized, so changing language throws them away and fetches them again, even though
        /// they were already fetched this session.
        @Test
        func storiesAreFetchedAgainWhenTheLocaleChanges() async {
            let previousLocale = Localization.Locale.currentLocale
            Localization.Locale.currentLocale = .init(.sv_SE)
            do {
                let swedishStories = [Self.makeStory(id: "sv")]
                let englishStories = [Self.makeStory(id: "en")]
                let mockClient = MockData.createMockYearInReviewClient(fetchStories: {
                    Localization.Locale.currentLocale.value == .sv_SE ? swedishStories : englishStories
                })
                sut = mockClient

                await withStore(flagEnabled: true) { store in
                    await store.fetchStories()
                    #expect(store.stories == swedishStories)

                    Localization.Locale.currentLocale.send(.en_SE)
                    await waitUntil(description: "Stories are fetched again in the new language") {
                        store.stories == englishStories
                    }
                    #expect(mockClient.events == [.getStories, .getStories])
                }
            }
            Localization.Locale.currentLocale = previousLocale

            await expectStoreAndClientReleased()
        }

        /// Sets the flag before creating the store, so the store's own flag subscription, which reacts to changes
        /// only, does not start fetches of its own while `body` runs. Restores the flag afterwards.
        private func withStore(flagEnabled: Bool, _ body: (YearInReviewStore) async -> Void) async {
            let previous = Dependencies.featureFlags().data
            Dependencies.featureFlags().data = .allOff(showYearInReview: flagEnabled)
            let store = YearInReviewStore()
            self.store = store
            await body(store)
            Dependencies.featureFlags().data = previous
        }

        private static func makeStory(id: String) -> Story {
            Story(id: id, title: "title \(id)", description: "text", fileUrl: nil)
        }
    }
}
