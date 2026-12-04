import AppStateContainer
import Combine
import Foundation
import Observation
import hCore

@MainActor
@PersistableStore
@Observable
public final class YearInReviewStore: AppStore {
    @ObservationIgnored @Inject private var client: YearInReviewClient

    /// Persisted so the Home chip is there on a cold start. Empty while the flag is off or when the member has no
    /// stories, so the chip only shows when there is something to play.
    public private(set) var stories: [Story] = []

    /// This session's fetch. A call while it is in flight, like a deep link arriving during Home's fetch, awaits
    /// it instead of reading the stories too early, and once it is done later calls do not fetch again. Nil until
    /// the first fetch, and cleared when the fetch fails or the stories are dropped, so the next call starts over.
    @ObservationIgnored @Transient private var fetch: Task<Void, Never>?
    @ObservationIgnored @Transient private var cancellables = Set<AnyCancellable>()

    public init() {
        Dependencies.featureFlags().publisher(for: \.data)
            .map(\.showYearInReview)
            .dropFirst()
            .removeDuplicates()
            .sink { [weak self] _ in Task { await self?.fetchStories() } }
            .store(in: &cancellables)

        // The stories come localized from the backend, so a language change throws them away and fetches them
        // again. Received on the main run loop so the Accept-Language header, which the app updates the same way
        // but subscribed earlier, is already in place when the fetch runs.
        Localization.Locale.currentLocale
            .dropFirst()
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                Task { await self?.resetStories() }
            }
            .store(in: &cancellables)
    }

    /// Drops the stories, persisted ones included, and fetches them again.
    private func resetStories() async {
        dropStories()
        await fetchStories()
    }

    /// Gated by the flag in the data layer, and fetched once per session, so Home appearing again or a deep link
    /// does not reload the stories. Turning the flag off removes them.
    public func fetchStories() async {
        guard Dependencies.featureFlags().showYearInReview else {
            dropStories()
            return
        }
        if fetch == nil {
            fetch = Task { await loadStories() }
        }
        await fetch?.value
    }

    /// Runs inside `fetch`; a cancelled fetch has been replaced and must not touch the store
    private func loadStories() async {
        do {
            let stories = try await client.getStories()
            guard !Task.isCancelled else { return }
            self.stories = stories
        } catch {
            // Keeps the persisted stories, and lets the next Home appearance try again
            guard !Task.isCancelled else { return }
            fetch = nil
        }
    }

    /// Empties the stories, persisted ones included, and stops any fetch in flight so it cannot refill them
    private func dropStories() {
        fetch?.cancel()
        fetch = nil
        stories = []
    }
}
