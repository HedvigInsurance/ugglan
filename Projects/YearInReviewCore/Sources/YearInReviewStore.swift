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

    /// The persisted stories are refreshed once per session; after that Home appearing again does not fetch.
    @Transient private var hasFetched = false
    @ObservationIgnored @Transient private var cancellables = Set<AnyCancellable>()

    public init() {
        Dependencies.featureFlags().publisher(for: \.data)
            .map(\.showYearInReview)
            .dropFirst()
            .removeDuplicates()
            .sink { [weak self] _ in Task { await self?.fetchStories() } }
            .store(in: &cancellables)
    }

    /// Gated by the flag in the data layer, and fetched once per session, so Home appearing again or a deep link
    /// does not reload the stories. Turning the flag off removes them.
    public func fetchStories() async {
        guard Dependencies.featureFlags().showYearInReview else {
            stories = []
            hasFetched = false
            return
        }
        guard !hasFetched else { return }
        hasFetched = true
        do {
            stories = try await client.getStories()
        } catch {
            // Keeps the persisted stories, and lets the next Home appearance try again
            hasFetched = false
        }
    }
}
