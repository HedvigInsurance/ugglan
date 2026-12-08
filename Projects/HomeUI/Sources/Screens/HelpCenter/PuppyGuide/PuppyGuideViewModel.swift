import AppStateContainer
import Foundation
import HomeCore
import hCore
import hCoreUI

@MainActor
@Observable
final class PuppyGuideViewModel {
    @ObservationIgnored private let store: HomeStore = globalAppStateContainer.get()

    var puppyGuide: PuppyGuide? { store.puppyGuideState.value }

    var viewState: ProcessingState { store.puppyGuideState.processingState }

    func load() async {
        await store.fetchPuppyGuideIfNeeded()
    }
}

@MainActor
@Observable
final class PuppyArticleViewModel {
    let id: String
    @ObservationIgnored private let store: HomeStore = globalAppStateContainer.get()

    init(id: String) {
        self.id = id
    }

    var story: PuppyGuideStory? { store.puppyGuideStory(id: id) }

    var viewState: ProcessingState {
        if case .loaded = store.puppyGuideState, story == nil {
            return .error(errorMessage: L10n.General.errorBody)
        }
        return store.puppyGuideState.processingState
    }

    func load() async {
        await store.fetchPuppyGuideIfNeeded()
    }

    func markAsRead() async {
        showError(await store.markPuppyGuideStoryAsRead(id: id))
    }

    func rate(_ rating: Int) async {
        showError(await store.ratePuppyGuideStory(id: id, rating: rating))
    }

    private func showError(_ error: Error?) {
        guard let error else { return }
        Toasts.shared.displayToastBar(toast: .init(type: .error, text: error.localizedDescription))
    }
}
