import AppStateContainer
import ChatUI
import ClaimsCore
import Combine
import ContractsCore
import CrossSellCore
import Foundation
import HomeCore
import PaymentCore
import SwiftUI
import YearInReviewCore
import hCore
import hCoreUI

public struct HomeScreen: View {
    @State var vm = HomeVM()

    public init() {}

    public var body: some View {
        ActiveHomeView()
            .trackVisibility(as: HomeScreen.self)
            .onAppear {
                vm.fetchHomeState()
            }
    }
}

@MainActor
@Observable
class HomeVM {
    @ObservationIgnored private var chatNotificationsTimerCancellable: AnyCancellable?
    @ObservationIgnored private var claimsTimerCancellable: AnyCancellable?
    @ObservationIgnored private var isObservingDidBecomeActive = false
    private let contractStore: ContractStore = globalAppStateContainer.get()
    private let homeStore: HomeStore = globalAppStateContainer.get()
    private let yearInReviewStore: YearInReviewStore = globalAppStateContainer.get()
    private let claimsStore: ClaimsStore = globalAppStateContainer.get()
    private let crossSellStore: CrossSellStore = globalAppStateContainer.get()
    private let paymentStore: PaymentStore = globalAppStateContainer.get()

    func fetchHomeState() {
        addObserverForApplicationDidBecomeActive()
        Task { await homeStore.fetchHomeData() }
        Task { await homeStore.fetchOngoingQuotes() }
        Task { await yearInReviewStore.fetchStories() }
        Task { await homeStore.fetchChatNotifications() }
        Task { await crossSellStore.fetchHomeCrossSells() }
        Task { await crossSellStore.fetchAddonBanners() }
        Task { await contractStore.fetchContracts() }
        Task { await paymentStore.fetchAllPaymentData() }
        Task { await fetchClaims() }

        chatNotificationsTimerCancellable = Timer.publish(every: 10, on: .main, in: .common)
            .autoconnect()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self else { return }
                guard VisibleScreenTracker.isVisible(HomeScreen.self) else { return }
                Task { await self.homeStore.fetchChatNotifications() }
            }

        claimsTimerCancellable = Timer.publish(every: 120, on: .main, in: .common)
            .autoconnect()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self else { return }
                guard VisibleScreenTracker.isVisible(HomeScreen.self) else { return }
                Task { await self.fetchClaims() }
            }
    }

    private func fetchClaims() async {
        async let activeClaims: () = claimsStore.fetchActiveClaims()
        async let claimInProgress: () = claimsStore.fetchClaimInProgress()
        _ = await (activeClaims, claimInProgress)
    }

    /// Registered on first fetch rather than in `init`: `@State var vm = HomeVM()` builds a throwaway
    /// instance on every `HomeScreen` init, and each one would otherwise add its own observer.
    private func addObserverForApplicationDidBecomeActive() {
        guard !isObservingDidBecomeActive else { return }
        isObservingDidBecomeActive = true
        Task {
            let isLoggedIn = await ApplicationContext.shared.isLoggedIn
            if isLoggedIn {
                NotificationCenter.default.addObserver(
                    self,
                    selector: #selector(notification),
                    name: UIApplication.didBecomeActiveNotification,
                    object: nil
                )
            }
        }
    }

    @objc func notification(notification _: Notification) {
        guard VisibleScreenTracker.isVisible(HomeScreen.self) else { return }
        Task { [weak self] in
            self?.fetchHomeState()
        }
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }
}

@MainActor private func fetchDependenciesForPreview() {
    Localization.Locale.currentLocale.send(.en_SE)
    Dependencies.shared.add(module: Module { () -> HomeClient in HomeClientDemo() })
    Dependencies.shared.add(module: Module { () -> FeatureFlagsClient in FeatureFlagsDemo() })
    Dependencies.shared.add(module: Module { () -> FetchContractsClient in FetchContractsClientDemo() })
    Dependencies.shared.add(module: Module { () -> hPaymentClient in hPaymentClientDemo() })
    Dependencies.shared.add(module: Module { () -> DateService in DateService() })
    Dependencies.shared.add(module: Module { () -> hFetchClaimsClient in FetchClaimsClientDemo() })
    Dependencies.shared.add(module: Module { () -> CrossSellClient in CrossSellClientDemo() })
}

/// The override must land after the demo fetches of `fetchHomeState()`, which would otherwise
/// overwrite it with the demo client's `.active` state.
@MainActor private func previewMemberState(_ state: MemberContractState, _ futureStatus: FutureStatus) {
    Task {
        let store: HomeStore = globalAppStateContainer.get()
        await store.fetchMemberState()
        await delay(0.3)
        store.setMemberContractState(state, contracts: [])
        store.setFutureStatus(futureStatus)
    }
}

#Preview("Active") {
    fetchDependenciesForPreview()
    previewMemberState(.active, .none)

    return HomeScreen()
        .environment(HomeNavigationViewModel())
}

#Preview("ActiveInFuture") {
    fetchDependenciesForPreview()
    DeleteAccountStatus.remove(for: "ID")
    previewMemberState(.future, .activeInFuture(inceptionDate: "2023-11-23"))

    return HomeScreen()
        .environment(HomeNavigationViewModel())
}

#Preview("PendingSwitchable") {
    fetchDependenciesForPreview()
    previewMemberState(.future, .pendingSwitchable)

    return HomeScreen()
        .environment(HomeNavigationViewModel())
}

#Preview("PendingNonswitchable") {
    fetchDependenciesForPreview()
    previewMemberState(.future, .pendingNonswitchable)

    return HomeScreen()
        .environment(HomeNavigationViewModel())
}

#Preview("Terminated") {
    fetchDependenciesForPreview()
    previewMemberState(.terminated, .pendingSwitchable)

    return HomeScreen()
        .environment(HomeNavigationViewModel())
}

#Preview("Loading") {
    fetchDependenciesForPreview()
    previewMemberState(.loading, .none)

    return HomeScreen()
        .environment(HomeNavigationViewModel())
}

#Preview("Deleted") {
    fetchDependenciesForPreview()
    DeleteAccountStatus.save(for: "ID")
    previewMemberState(.active, .pendingSwitchable)

    return HomeScreen()
        .environment(HomeNavigationViewModel())
}

public enum HomeRouterAction: TrackingViewNameProtocol, NavigationTitleProtocol {
    public var navigationTitle: String? {
        L10n.chatConversationInbox
    }

    public var nameForTracking: String {
        String(describing: InboxView.self)
    }

    case inbox
}
