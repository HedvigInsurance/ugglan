import AddonsCore
import AddonsUI
import AppStateContainer
import ChangeMileageCore
import ChangeMileageUI
import ChangeTierCore
import ChangeTierUI
import ChatCore
import ChatUI
import ClaimsCore
import ClaimsUI
import Combine
import ContractsCore
import ContractsUI
import CrossSellCore
import CrossSellUI
import EditStakeholdersCore
import EditStakeholdersUI
import Environment
import Forever
import Foundation
import HomeCore
import HomeUI
import InsuranceEvidence
import Market
import MoveFlowCore
import MoveFlowUI
import PaymentCore
import PaymentUI
import ProfileCore
import ProfileUI
import SafariServices
import SubmitClaimChat
import SwiftUI
@_spi(Advanced) import SwiftUIIntrospect
import TerminateContractsUI
import TravelCertificateUI
import YearInReviewCore
import YearInReviewUI
import hCore
import hCoreUI

// MARK: - Helper Classes

@MainActor
class PushNotificationHandler {
    weak var viewModel: LoggedInNavigationViewModel?
    private let contractStore: ContractStore = globalAppStateContainer.get()

    func handle(_ notification: Notification) {
        guard let object = notification.object as? PushNotificationType else { return }

        switch object {
        case .NEW_MESSAGE:
            handleNewMessage(notification)
        case .OPEN_FOREVER_TAB, .REFERRAL_SUCCESS, .REFERRALS_ENABLED:
            handleForeverTab()
        case .CONNECT_DIRECT_DEBIT:
            handleConnectDirectDebit()
        case .PAYMENT_FAILED:
            handlePaymentFailed()
        case .CROSS_SELL, .OPEN_INSURANCE_TAB:
            handleInsuranceTab()
        case .OPEN_CONTACT_INFO:
            handleContactInfo()
        case .CHANGE_TIER:
            handleChangeTierNotification(notification)
        case .ADDON_TRAVEL:
            Task { await handleAddon(type: .travelPlus, contractId: nil) }
        case .ADDON_CAR_PLUS:
            Task { await handleAddon(type: .carPlus, contractId: nil) }
        case .OPEN_CLAIM, .CLAIM_CLOSED:
            handleClaimNotification(notification)
        case .INSURANCE_EVIDENCE:
            handleInsuranceEvidence()
        case .TRAVEL_CERTIFICATE:
            handleTravelCertificate()
        case .PAYOUT:
            viewModel?.showPayout()
        }
    }

    private func handleNewMessage(_ notification: Notification) {
        let userInfo = notification.userInfo
        let conversationId = userInfo?["conversationId"] as? String
        NotificationCenter.default.post(
            name: .openChat,
            object: ChatType.conversationId(id: conversationId ?? "")
        )
    }

    private func handleForeverTab() {
        UIApplication.shared.getRootViewController()?.dismiss(animated: true)
        viewModel?.selectedTab = 2
    }

    private func handleConnectDirectDebit() {
        viewModel?.homeNavigationVm.payinSetupProvider = .trustly
    }

    private func handlePaymentFailed() {
        UIApplication.shared.getRootViewController()?.dismiss(animated: true)
        viewModel?.selectedTab = 3
    }

    private func handleInsuranceTab() {
        UIApplication.shared.getRootViewController()?.dismiss(animated: true)
        viewModel?.selectedTab = 1
    }

    private func handleContactInfo() {
        viewModel?.isReviewContactInfoPresented = true
    }

    private func handleChangeTierNotification(_ notification: Notification) {
        UIApplication.shared.getRootViewController()?.dismiss(animated: true)
        let userInfo = notification.userInfo
        let contractId = userInfo?["contractId"] as? String
        handleChangeTier(contractId: contractId)
    }

    private func handleClaimNotification(_ notification: Notification) {
        let userInfo = notification.userInfo
        let claimId = userInfo?["claimId"] as? String
        Task { await handleClaimDetails(claimId: claimId) }
    }

    private func handleTravelCertificate() {
        viewModel?.isTravelInsurancePresented = true
    }

    func handleChangeTier(contractId: String?) {
        if let contractId, let contract: ContractsCore.Contract = contractStore.contractForId(contractId) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak viewModel] in
                viewModel?.isChangeTierPresented = .init(
                    source: .changeTier,
                    contracts: [
                        .init(
                            contractId: contractId,
                            contractDisplayName: contract.currentAgreement?.productVariant.displayName ?? "",
                            contractExposureName: contract.exposureDisplayName,
                            typeOfContract: contract.typeOfContract
                        )
                    ]
                )
            }
        } else {
            let contractsSupportingChangingTier: [ChangeTierContract] = contractStore.activeContracts
                .filter(\.supportsChangeTier)
                .map {
                    .init(
                        contractId: $0.id,
                        contractDisplayName: $0.currentAgreement?.productVariant.displayName ?? "",
                        contractExposureName: $0.exposureDisplayName,
                        typeOfContract: $0.typeOfContract
                    )
                }
            viewModel?.isChangeTierPresented = ChangeTierContractsInput(
                source: .changeTier,
                contracts: contractsSupportingChangingTier
            )
        }
    }

    func handleAddon(
        type: AddonBanner.AddonType,
        contractId: String?,
        analyticsOrigin: AddonAnalyticsOrigin? = nil
    ) async {
        do {
            let client: FetchContractsClient = Dependencies.shared.resolve()

            // take the first one that hast same type
            if let addonBanner = try await client.getAddonBanners(source: .deeplink)
                .filter({ $0.addonType == type })
                .first
            {
                let addonContracts = addonBanner.contractIds.compactMap {
                    contractStore.contractForId($0)
                }

                guard !addonContracts.isEmpty else {
                    throw AddonsError.missingContracts
                }

                let contractInfos = addonContracts.map(\.asAddonContractInfo)
                viewModel?.isAddonPresented = .init(
                    addonSource: .deeplink,
                    contractInfos: contractInfos,
                    analyticsOrigin: analyticsOrigin
                )
            }
        } catch {
            Toasts.shared.displayToastBar(toast: .init(type: .error, text: error.localizedDescription))
        }
    }

    func handleClaimDetails(claimId: String?) async {
        guard let viewModel = viewModel else { return }
        if let claimId {
            let claimDetailsService = FetchClaimDetailsService(id: claimId)
            do {
                let claim = try await claimDetailsService.getWithPartnerFallback()
                UIApplication.shared.getRootViewController()?.dismiss(animated: true)
                viewModel.selectedTab = 0
                Task { [weak viewModel] in
                    await delay(0.2)
                    viewModel?.homeNavigationVm.router.push(claim)
                }
            } catch {
                Toasts.shared.displayToastBar(toast: .init(type: .error, text: L10n.General.defaultError))
            }
        } else {
            Toasts.shared.displayToastBar(toast: .init(type: .error, text: L10n.General.defaultError))
        }
    }

    func handleInsuranceEvidence() {
        Task { [weak viewModel] in
            do {
                let profileClient: ProfileClient = Dependencies.shared.resolve()
                let canCreate = try await profileClient.getProfileState().canCreateInsuranceEvidence
                if canCreate {
                    viewModel?.isInsuranceEvidencePresented = true
                }
            } catch {}
        }
    }
}

@MainActor
class DeepLinkHandler {
    weak var viewModel: LoggedInNavigationViewModel?
    private let contractStore: ContractStore = globalAppStateContainer.get()

    /// The cross-sell sheets tag their add-on link with `source`, so the purchase is reported as that sheet's.
    /// The flow itself still runs as for any add-on deep link.
    private func handleAddonDeeplink(_ url: URL, type: AddonBanner.AddonType) {
        let contractId = url.getParameter(property: .contractId)
        let analyticsOrigin = url.getParameter(property: .source).flatMap(AddonAnalyticsOrigin.init(rawValue:))
        Task { [weak viewModel] in
            await viewModel?.handleAddon(type: type, contractId: contractId, analyticsOrigin: analyticsOrigin)
        }
    }
    func handle(_ deepLinkUrl: URL?) {
        guard let url = deepLinkUrl else { return }
        guard let deepLink = DeepLink.getType(from: url) else {
            if !Environment.current.isDeeplink(url) {
                viewModel?.openUrl(url: url)
            }
            return
        }

        switch deepLink {
        case .forever:
            dismissAndSelectTab(2)
        case .directDebit:
            viewModel?.homeNavigationVm.payinSetupProvider = .trustly
        case .profile:
            dismissAndSelectTab(4)
        case .insurances:
            dismissAndSelectTab(1)
        case .home:
            dismissAndSelectTab(0)
        case .sasEuroBonus:
            viewModel?.isEuroBonusPresented = true
        case .contract:
            handleContractDeeplink(url)
        case .payments:
            dismissAndSelectTab(3)
        case .travelCertificate:
            viewModel?.isTravelInsurancePresented = true
        case .insuranceEvidence:
            viewModel?.handleInsuranceEvidence()
        case .helpCenter:
            handleHelpCenterDeeplink(url)
        case .helpCenterTopic:
            handleHelpCenterTopic(url)
        case .helpCenterQuestion:
            handleHelpCenterQuestion(url)
        case .puppyGuide:
            handlePuppyGuideDeeplink()
        case .moveContract:
            viewModel?.isMoveContractPresented =
                url.getParameter(property: .source) == DeepLink.terminateContract.rawValue
                ? .termination : .insurance
        case .terminateContract:
            handleTerminateContract(url)
        case .conversation:
            handleDeeplinkConversation(url)
        case .chat, .inbox:
            NotificationCenter.default.post(name: .openChat, object: ChatType.inbox)
        case .contactInfo:
            handleDeeplinkContactInfo()
        case .changeTier:
            viewModel?.handleChangeTier(contractId: url.getParameter(property: .contractId))
        case .changeMileage:
            viewModel?.handleChangeMileage(contractId: url.getParameter(property: .contractId))
        case .travelAddon:
            handleAddonDeeplink(url, type: .travelPlus)
        case .carPlusAddon:
            handleAddonDeeplink(url, type: .carPlus)

        case .editCoInsured:
            handleEditStakeholders(url: url)
        case .editCoOwners:
            handleEditCoOwner(url: url)
        case .claimDetails:
            Task { [weak viewModel] in
                await viewModel?.handleClaimDetails(claimId: url.getParameter(property: .claimId))
            }
        case .submitClaim:
            let store: ClaimsStore = globalAppStateContainer.get()
            viewModel?.homeNavigationVm.claimsAutomationStartInput = .init(type: store.startClaimType)
        case .claimChat:
            handleChatClaimDeeplink(url)
        case .missingPetChipId:
            handleMissingPetChipIds(url)
        case .payout:
            viewModel?.showPayout()
        case .manualCharge:
            handleManualCharge()
        case .connectPayment:
            viewModel?.homeNavigationVm.isPaymentMethodsPresented = true
        case .connectSwish:
            viewModel?.homeNavigationVm.payinSetupProvider = .swish
        case .yearInReview:
            handleYearInReview()
        }
    }

    /// Opens the stories only when there are some: the store's fetch checks the flag and is a no-op once they
    /// are loaded, and a member without stories gets nothing rather than an empty screen.
    private func handleYearInReview() {
        Task { [weak viewModel] in
            let yearInReviewStore: YearInReviewStore = globalAppStateContainer.get()
            await yearInReviewStore.fetchStories()
            let stories = yearInReviewStore.stories
            guard !stories.isEmpty else { return }
            dismissAndSelectTab(0)
            viewModel?.homeNavigationVm.yearInReview = .init(stories: stories)
        }
    }

    private func handleManualCharge() {
        Task { [weak viewModel] in
            let paymentStore: PaymentStore = globalAppStateContainer.get()
            await paymentStore.getMissedPayment(forceUpdate: true)

            if paymentStore.loadMissedPaymentError != nil {
                Toasts.shared.displayToastBar(toast: .init(type: .error, text: L10n.General.defaultError))
            } else if let missedPaymentData = paymentStore.missedPaymentData {
                viewModel?.missedPaymentData = missedPaymentData
            } else {
                Toasts.shared.displayToastBar(
                    toast: .init(
                        type: .info,
                        text: L10n.paymentsPaymentOverdueMissingTitle,
                        description: L10n.paymentsPaymentOverdueMissingSubtitle
                    )
                )
            }
        }
    }

    private func handleMissingPetChipIds(_ url: URL) {
        Task { [weak viewModel] in
            await contractStore.fetchContracts()
            let contractId = url.getParameter(property: .contractId)
            viewModel?.openMissingPetChipId(contractId: contractId)
        }
    }

    private func handleChatClaimDeeplink(_ url: URL) {
        dismissAndSelectTab(0)
        let store: ClaimsStore = globalAppStateContainer.get()
        viewModel?.homeNavigationVm.claimsAutomationStartInput = .init(type: store.startClaimType)
    }

    private func dismissAndSelectTab(_ tab: Int) {
        UIApplication.shared.getRootViewController()?.dismiss(animated: true)
        viewModel?.selectedTab = tab
    }

    private func handleContractDeeplink(_ url: URL) {
        dismissAndSelectTab(1)
        let contractId = url.getParameter(property: .contractId)
        let initialTab = ContractDetailsViews(deepLinkDestination: url.getParameter(property: .destination))
        if let contractId, let contract: ContractsCore.Contract = contractStore.contractForId(contractId) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak viewModel] in
                let route = ContractDetailRoute(contract: contract, initialTab: initialTab)
                viewModel?.contractsNavigationVm.contractsRouter.popToRoot()
                viewModel?.contractsNavigationVm.contractsRouter.push(route)
            }
        }
    }

    private func handleHelpCenterDeeplink(_ url: URL) {
        if viewModel?.homeNavigationVm.isHelpCenterPresented == true {
            viewModel?.helpCenterVm.router.popToRoot()
            viewModel?.homeNavigationVm.openChat = nil
        } else {
            dismissAndSelectTab(0)
            viewModel?.homeNavigationVm.isHelpCenterPresented = true
        }
    }

    private func handleHelpCenterTopic(_ url: URL) {
        if let id = url.getParameter(property: .id) {
            Task { [weak viewModel] in
                let store: HomeStore = globalAppStateContainer.get()
                if store.helpCenterFAQModel == nil {
                    await store.fetchFAQ()
                }
                if let helpCenterFAQModel = store.helpCenterFAQModel,
                    let topic = helpCenterFAQModel.topics.first(where: { $0.id == id })
                {
                    viewModel?.isFaqTopicPresented = topic
                }
            }
        }
    }

    private func handleHelpCenterQuestion(_ url: URL) {
        if let id = url.getParameter(property: .id) {
            Task { [weak viewModel] in
                let store: HomeStore = globalAppStateContainer.get()
                if store.getAllFAQ()?.first(where: { $0.id == id }) == nil {
                    await store.fetchFAQ()
                }
                if let question = store.getAllFAQ()?.first(where: { $0.id == id }) {
                    viewModel?.isFaqPresented = question
                }
            }
        }
    }

    private func handlePuppyGuideDeeplink() {
        let featureFlags = Dependencies.featureFlags()
        guard featureFlags.isPuppyGuideEnabled else { return }
        viewModel?.helpCenterVm.pendingPuppyGuideRoute = .list
        if viewModel?.homeNavigationVm.isHelpCenterPresented != true {
            dismissAndSelectTab(0)
            viewModel?.homeNavigationVm.isHelpCenterPresented = true
        }
    }

    private func handleTerminateContract(_ url: URL) {
        guard let viewModel = viewModel else { return }
        let contractId = url.getParameter(property: .contractId)
        if let contractId, let contract: ContractsCore.Contract = contractStore.contractForId(contractId) {
            Task { [weak viewModel] in
                do {
                    await delay(0.2)
                    let contractsConfig = [contract.asTerminationConfirmConfig]
                    try await viewModel?.terminateInsuranceVm.start(with: contractsConfig)
                } catch let exception {
                    Toasts.shared.displayToastBar(
                        toast: .init(type: .error, text: exception.localizedDescription)
                    )
                }
            }
        } else {
            Task { [weak viewModel] in
                do {
                    await delay(0.2)
                    let contractsConfig = contractStore.activeContracts
                        .filter(\.supportsTermination)
                        .map(\.asTerminationConfirmConfig)
                    try await viewModel?.terminateInsuranceVm.start(with: contractsConfig)
                } catch let exception {
                    Toasts.shared.displayToastBar(
                        toast: .init(type: .error, text: exception.localizedDescription)
                    )
                }
            }
        }
    }

    private func handleDeeplinkConversation(_ url: URL) {
        let conversationId = url.getParameter(property: .conversationId)
        Task {
            let conversationClient: ConversationsClient = Dependencies.shared.resolve()
            let conversations = try? await conversationClient.getConversations()
            let isValidConversation = conversations?.first(where: { $0.id == conversationId })

            if let conversationId, isValidConversation != nil {
                NotificationCenter.default.post(
                    name: .openChat,
                    object: ChatType.conversationId(id: conversationId)
                )
            } else {
                NotificationCenter.default.post(name: .openChat, object: ChatType.inbox)
            }
        }
    }

    private func handleDeeplinkContactInfo() {
        viewModel?.isReviewContactInfoPresented = true
    }

    private func handleEditStakeholders(url: URL) {
        handleEditStakeholder(url: url, type: .coInsured)
    }

    private func handleEditCoOwner(url: URL) {
        handleEditStakeholder(url: url, type: .coOwner)
    }

    private func handleEditStakeholder(url: URL, type: StakeholderType) {
        guard let viewModel = viewModel else { return }
        Task {
            if let contractId = url.getParameter(property: .contractId),
                let contract: ContractsCore.Contract = contractStore.contractForId(contractId)
            {
                let contractConfig: StakeholdersConfig = .init(
                    contract: contract,
                    stakeholderType: type,
                    fromInfoCard: false
                )

                viewModel.homeNavigationVm.editStakeholdersVm.start(fromContract: contractConfig)
            } else {
                // select insurance
                viewModel.homeNavigationVm.editStakeholdersVm.start(stakeholderType: type)
            }
        }
    }
}

// MARK: - Views

struct LoggedInNavigation: View {
    @Bindable var vm: LoggedInNavigationViewModel
    @State private var router = NavigationRouter()
    @State private var foreverRouter = NavigationRouter()
    @SwiftUI.Environment(MainNavigationViewModel.self) private var mainNavigationVm
    private let contractStore: ContractStore = globalAppStateContainer.get()
    var body: some View {
        TabView(selection: $vm.selectedTab) {
            homeTab
            contractsTab
            foreverTab
            paymentsTab
            profileTab
        }
        .onChange(of: vm.selectedTab) { _, newTab in
            vm.contractsNavigationVm.isActiveTab = (newTab == 1)
        }
        .handleLoggedInPresentations(with: vm)
        .introspect(.tabView, on: .iOS(.v17...)) { tabBar in
            vm.tabBar = tabBar
        }
        .detent(
            presented: $vm.askForPushNotification,
            options: .constant(.withoutGrabber)
        ) { [weak vm] in
            AskForPushNotifications(
                text: L10n.claimsActivateNotificationsBody,
                onActionExecuted: {
                    vm?.askForPushNotification = false
                },
                wrapWithForm: true
            )
            .embededInNavigation(
                tracking: "AskForPushNotifications"
            )
        }
        .detent(
            presented: $vm.isReviewContactInfoPresented,
            options: .constant(.alwaysOpenOnTop),
        ) {
            MyInfoView(presentationMode: .sheet)
                .navigationTitle(L10n.missingContactInfoCardButton)
                .embededInNavigation(
                    options: [.largeNavigationBar],
                    tracking: ProfileRouterType.myInfo
                )
        }
        .detent(
            presented: $vm.isEditEmailPresented,
            options: .constant(.alwaysOpenOnTop),
        ) {
            MyInfoView(presentationMode: .sheet, fields: .emailOnly)
                .navigationTitle(L10n.emailRowTitle)
                .embededInNavigation(
                    options: [.largeNavigationBar],
                    tracking: ProfileRouterType.myInfo
                )
        }
        .detent(
            presented: $vm.isAnalyticsConsentPresented,
            options: .constant(.alwaysOpenOnTop),
        ) { [weak vm] in
            AnalyticsConsentScreen { _ in
                await delay(0.8)
                vm?.isAnalyticsConsentPresented = false
            }
            .hFormContentPosition(.compact)
            .navigationTitle(L10n.settingsUsageDataTitle)
            .withDismissButton()
            .embededInNavigation(
                tracking: ProfileRouterType.usageData
            )
        }
        .handleMissedPayment(data: $vm.missedPaymentData)
    }

    var homeTab: some View {
        HomeTab(homeNavigationVm: vm.homeNavigationVm, loggedInVm: vm)
            .environment(router)
            .tabItem {
                vm.selectedTab == 0 ? hCoreUIAssets.homeTabActive.view : hCoreUIAssets.homeTab.view
                hText(L10n.tabHomeTitle)
            }
            .tag(0)
    }

    var contractsTab: some View {
        ContractsNavigation(contractsNavigationVm: vm.contractsNavigationVm) { redirectType in
            switch redirectType {
            case .chat:
                ChatScreen(
                    vm: .init(
                        chatService: NewConversationService()
                    )
                )
            case .movingFlow:
                HandleMoving()
            case let .pdf(document):
                PDFPreview(document: document)
            case let .changeTier(input):
                ChangeTierNavigation(input: input)
            }
        } redirectAction: { action in
            switch action {
            case let .termination(terminateAction):
                switch terminateAction {
                case .done:
                    Task { await contractStore.fetchContracts() }
                    let homeStore: HomeStore = globalAppStateContainer.get()
                    Task { await homeStore.fetchQuickActions() }
                case .chat:
                    NotificationCenter.default.post(name: .openChat, object: ChatType.newConversation)
                case let .openFeedback(url):
                    vm.openUrl(url: url)
                case .changeTierFoundBetterPriceStarted, .changeTierMissingCoverageAndTermsStarted:
                    break
                }
            }
        }
        .handleEditStakeholders(with: vm.contractsNavigationVm.editStakeholdersVm)
        .tabItem {
            vm.selectedTab == 1
                ? hCoreUIAssets.contractTabActive.view : hCoreUIAssets.contractTab.view
            hText(L10n.tabInsurancesTitle)
        }
        .tag(1)
    }

    private func fetchContracts() {
        // delay since we don't have a terms version right after the insurance is created
        Task {
            await delay(1)
            await contractStore.fetchContracts()
        }
    }

    var foreverTab: some View {
        ForeverNavigation(useOwnNavigation: true)
            .environment(foreverRouter)
            .tabItem {
                vm.selectedTab == 2 ? hCoreUIAssets.foreverTabActive.view : hCoreUIAssets.foreverTab.view
                hText(L10n.tabReferralsTitle)
            }
            .tag(2)
    }

    var paymentsTab: some View {
        PaymentsNavigation(paymentsNavigationVm: vm.paymentsNavigationVm)
            .tabItem {
                vm.selectedTab == 3
                    ? hCoreUIAssets.paymentsTabActive.view : hCoreUIAssets.paymentsTab.view
                hText(L10n.tabPaymentsTitle)
            }
            .tag(3)
    }

    var profileTab: some View {
        ProfileNavigation(
            profileNavigationViewModel: vm.profileNavigationVm,
            renewalCard: { RenewalCardView(showCoInsured: false) }
        ) { redirectType in
            switch redirectType {
            case .travelCertificate:
                TravelCertificateNavigation(
                    vm: vm.travelCertificateNavigationVm,
                    infoButtonPlacement: .trailing,
                    useOwnNavigation: false
                )
                .handleEditStakeholders(
                    with: vm.travelCertificateNavigationVm.editStakeholdersVm
                )
            case .deleteAccount:
                let claimsStore: ClaimsStore = globalAppStateContainer.get()
                let model = DeleteAccountViewModel(
                    claimsStore: claimsStore,
                    contractsStore: contractStore
                )

                DeleteAccountView(
                    vm: model
                )
                .environment(vm.profileNavigationVm)
            case .pickLanguage:
                LanguagePickerView {
                    // show loading screen since we everything needs to be updated
                    mainNavigationVm.hasLaunchFinished = false
                    vm.profileNavigationVm.isLanguagePickerPresented = false
                    let store: ProfileStore = globalAppStateContainer.get()
                    Task { await store.updateLanguage() }
                    // show home screen with updated langauge
                    mainNavigationVm.loggedInVm = .init()
                    Task {
                        await delay(0.5)
                        mainNavigationVm.hasLaunchFinished = true
                    }
                } onCancel: {
                    vm.profileNavigationVm.isLanguagePickerPresented = false
                }
            case let .deleteRequestLoading(state):
                DeleteRequestLoadingView(
                    screenState: state,
                    dismissAction: { profileDismissAction in
                        switch profileDismissAction {
                        case .makeHomeTabActiveAndOpenChat:
                            vm.selectedTab = 0
                            NotificationCenter.default.post(name: .openChat, object: ChatType.newConversation)
                        default:
                            vm.selectedTab = 0
                        }
                    }
                )
                .embededInNavigation(tracking: ProfileRedirectType.deleteRequestLoading(state: state))
            }
        }
        .tabItem {
            vm.selectedTab == 4 ? hCoreUIAssets.profileTabActive.view : hCoreUIAssets.profileTab.view
            hText(L10n.ProfileTab.title)
        }
        .tag(4)
    }
}

struct HandleMoving: View {
    private let contractStore: ContractStore = globalAppStateContainer.get()
    var source: MovingFlowSource = .insurance
    var body: some View {
        MovingFlowNavigation(
            source: source,
            onMoved: {
                Task { await contractStore.fetchContracts() }
            }
        )
    }
}

struct HomeTab: View {
    @Bindable var homeNavigationVm: HomeNavigationViewModel
    let loggedInVm: LoggedInNavigationViewModel
    @AppObservedObject private var crossSellStore: CrossSellStore
    @AppObservedObject private var contractStore: ContractStore
    @Namespace private var toolbarTransitionNamespace

    /// Add-on rows in the cross-sell sheets open the purchase flow rather than a store URL,
    /// and the flow's input needs contract data the CrossSell module cannot reach.
    /// The detent only opens with other cross-sells, all fetched for the sheet's source, so the first one tells
    /// which sheet purchases are reported as.
    private func presentAddon(for banner: AddonBanner, from crossSells: CrossSells) {
        let contractInfos = contractStore.getAddonContractInfosFor(contractIds: banner.contractIds)
        homeNavigationVm.isAddonPresented = .init(
            addonSource: .homeCrossSellSheet,
            contractInfos: contractInfos,
            analyticsOrigin: crossSells.others.first?.source.addonAnalyticsOrigin
        )
    }

    var body: some View {
        hNavigationStack(router: homeNavigationVm.router, options: .ignoreNavigationBarVisibility, tracking: self) {
            HomeScreen()
                .routerDestination(for: ClaimModel.self, options: [.hidesBottomBarWhenPushed]) { claim in
                    openClaimDetails(
                        claim: claim,
                        type: claim.isPartnerClaim ? .partnerClaim(id: claim.id) : .claim(id: claim.id)
                    )
                }
                .routerDestination(for: HomeRouterAction.self) { _ in
                    InboxView()
                        .environment(homeNavigationVm)
                }
        }
        .environment(homeNavigationVm)
        .handleAddPaymentMethod(presented: $homeNavigationVm.isAddPaymentMethodPresented)
        .handlePaymentMethods(presented: $homeNavigationVm.isPaymentMethodsPresented)
        .handlePayinSetupDeepLink(provider: $homeNavigationVm.payinSetupProvider)
        .handleEditStakeholders(with: homeNavigationVm.editStakeholdersVm)
        .handleClaimFlow(
            startInput: $homeNavigationVm.claimsAutomationStartInput
        ) {
            Task {
                let store: ClaimsStore = globalAppStateContainer.get()
                await store.fetchClaimInProgress()
            }
        }
        .handleAddons(input: $homeNavigationVm.isAddonPresented)
        .handleQuickActions(with: homeNavigationVm.quickActionsVm) { redirectType in
            quickActionRedirect(for: redirectType)
        }
        .modally(
            presented: $homeNavigationVm.isHelpCenterPresented,
            options: .constant(.alwaysOpenOnTop)
        ) {
            HelpCenterNavigation(
                helpCenterVm: loggedInVm.helpCenterVm
            ) { redirectType in
                quickActionRedirect(for: redirectType)
            }
            .environment(homeNavigationVm)
        }
        .detent(
            item: $homeNavigationVm.navBarItems.isNewOfferPresentedCenter,
            presentationStyle: .center,
            options: .constant([.alwaysOpenOnTop])
        ) { crossSell in
            CrossSellingCentered(crossSell: crossSell)
        }
        .detent(
            item: $homeNavigationVm.navBarItems.isNewOfferPresentedModal,
            presentationStyle: .detent(style: [.large]),
            options: .constant([.alwaysOpenOnTop, .withoutGrabber])
        ) { crossSells in
            CrossSellingModal(crossSells: crossSells)
        }
        .detent(
            item: $homeNavigationVm.navBarItems.isNewOfferPresentedDetent,
            presentationStyle: .detent(style: [.height]),
            options: .constant([.alwaysOpenOnTop])
        ) { crossSells in
            CrossSellingDetent(
                crossSells: crossSells,
                addons: crossSellStore.addonBanners,
                onAddonTap: { banner in
                    homeNavigationVm.navBarItems.isNewOfferPresentedDetent = nil
                    presentAddon(for: banner, from: crossSells)
                }
            )
        }
        .sheet(item: $homeNavigationVm.navBarItems.isNewOfferSheetPresentedModal) { crossSells in
            CrossSellingModal(crossSells: crossSells)
                .zoomTransition(from: .crossSell(hasNewOffer: false))
        }
        .detent(
            item: $homeNavigationVm.openChat,
            presentationStyle: .detent(style: [.large]),
            options: $homeNavigationVm.openChatOptions,
            content: { openChat in
                ChatNavigation(
                    chatType: openChat.chatType,
                    redirectView: { viewType, onDone in
                        switch viewType {
                        case .notification:
                            AskForPushNotifications(
                                text: L10n.chatActivateNotificationsBody,
                                onActionExecuted: {
                                    onDone()
                                }
                            )
                        case let .claimDetailFor(claimId: claimId):
                            openClaimDetails(claim: nil, type: .conversation(claimId: claimId))
                        }
                    }
                )
            }
        )
        .detent(
            presented: $homeNavigationVm.isPayoutMethodPresented,
            presentationStyle: .detent(style: [.large]),
            options: .constant([.alwaysOpenOnTop])
        ) {
            PayoutNavigation()
                .environment(loggedInVm.paymentsNavigationVm)
        }
        .detent(
            presented: $homeNavigationVm.isForeverPresented,
            presentationStyle: .detent(style: [.large]),
            options: .constant([.alwaysOpenOnTop])
        ) {
            ForeverNavigation(useOwnNavigation: false)
                .navigationTitle(L10n.ReferralsInfoSheet.headline)
                .withDismissButton()
                .embededInNavigation(tracking: String(describing: ForeverNavigation.self))
        }
        .detent(
            item: $homeNavigationVm.isUpcomingPaymentPresented,
            presentationStyle: .detent(style: [.large]),
            options: .constant([.alwaysOpenOnTop])
        ) { upcomingPaymentData in
            PaymentDetailsView(data: upcomingPaymentData)
                .navigationTitle(L10n.paymentsUpcomingPayment)
                .withDismissButton()
                .embededInNavigation(tracking: String(describing: PaymentDetailsView.self))
        }
        .modally(item: $homeNavigationVm.yearInReview) { yearInReview in
            YearInReviewScreen(stories: yearInReview.stories)
                .withDismissButton()
                .embededInNavigation(tracking: String(describing: YearInReviewScreen.self))
        }
        .environment(\.toolbarTransitionNamespace, toolbarTransitionNamespace)
    }

    @ViewBuilder
    private func quickActionRedirect(for redirectType: HelpCenterRedirectType) -> some View {
        switch redirectType {
        case .moveFlow: HandleMoving()
        case .travelInsurance:
            TravelCertificateNavigation(
                vm: loggedInVm.travelCertificateNavigationVm,
                infoButtonPlacement: .leading,
                useOwnNavigation: true
            )
            .handleEditStakeholders(with: loggedInVm.travelCertificateNavigationVm.editStakeholdersVm)
        case let .deflect(data):
            SubmitClaimDeflectScreen(
                model: data,
                openChat: {
                    NotificationCenter.default.post(
                        name: .openChat,
                        object: ChatType.newConversation
                    )
                }
            )
            .navigationTitle(L10n.commonClaimEmergencyTitle)
            .withDismissButton()
            .embededInNavigation(
                options: [.navigationType(type: .large), .extendedNavigationWidth],
                tracking: LoggedInNavigationDetentType.submitClaimDeflect
            )
        }
    }

    private func openClaimDetails(claim: ClaimModel?, type: ClaimDetailsType) -> some View {
        ClaimDetailView(claim: claim, type: type)
            .navigationTitle(L10n.claimsYourClaim)
            .onDeinit {
                Task {
                    let claimsStore: ClaimsStore = globalAppStateContainer.get()
                    if claim?.showClaimClosedFlow ?? false, let claim = claim {
                        NotificationCenter.default.post(name: .openCrossSell, object: claim.asCrossSellInfo)
                        let service: hFetchClaimDetailsClient = Dependencies.shared.resolve()
                        do {
                            try await service.acknowledgeClosedStatus(for: claim.id)
                            await claimsStore.fetchActiveClaims()
                        } catch {
                            log.info("Failed to acknowledge closed claim status with error: \(error)")
                        }
                    }
                }
            }
    }
}

enum LoggedInNavigationDetentType: TrackingViewNameProtocol {
    var nameForTracking: String {
        switch self {
        case .submitClaimDeflect:
            return .init(describing: SubmitClaimDeflectScreen.self)
        case .error:
            return .init(describing: GenericErrorView.self)
        }
    }

    case submitClaimDeflect
    case error
}

@MainActor
@Observable
class LoggedInNavigationViewModel {
    var selectedTab = 0 {
        willSet {
            previousTab = selectedTab
        }
        didSet {
            // Deferred a turn so the tab bar has finished switching before it is touched.
            Task { @MainActor [weak self] in
                self?.handleTabSelection()
            }
        }
    }

    @ObservationIgnored var previousTab: Int = 0

    // MARK: - Helper Properties
    private let pushNotificationHandler = PushNotificationHandler()
    private let deepLinkHandler = DeepLinkHandler()

    let contractsNavigationVm = ContractsNavigationViewModel()
    let paymentsNavigationVm = PaymentsNavigationViewModel()
    let profileNavigationVm = ProfileNavigationViewModel()
    let homeNavigationVm = HomeNavigationViewModel()
    let helpCenterVm = HelpCenterNavigationViewModel()
    let travelCertificateNavigationVm = TravelCertificateNavigationViewModel()
    let terminateInsuranceVm = TerminateInsuranceViewModel()

    var isTravelInsurancePresented = false
    var isMoveContractPresented: MovingFlowSource?
    var isChangeTierPresented: ChangeTierContractsInput?
    var isChangeMileagePresented: ChangeMileageInput?
    var isAddonPresented: ChangeAddonInput?
    var missingPetChipIdInput: MissingPetChipIdInput?
    var isInsuranceEvidencePresented = false
    var isEuroBonusPresented = false
    var isFaqTopicPresented: FaqTopic?
    var isFaqPresented: FAQModel?
    var askForPushNotification = false
    var isReviewContactInfoPresented = false
    var isEditEmailPresented = false
    var isAnalyticsConsentPresented = false
    var missedPaymentData: MissedPaymentData?
    var hasMissedPayment = false
    @ObservationIgnored private var showsPaymentBadge = false
    private let contractStore: ContractStore = globalAppStateContainer.get()

    @ObservationIgnored private var cancellables = Set<AnyCancellable>()
    @ObservationIgnored weak var tabBar: UITabBarController? {
        didSet {
            if #available(iOS 18, *), UIDevice.current.userInterfaceIdiom == .pad {
                tabBar?.traitOverrides.horizontalSizeClass = .compact
            }
            Task { @MainActor [weak self] in
                self?.updatePaymentsBadge()
            }
        }
    }

    init() {
        pushNotificationHandler.viewModel = self
        deepLinkHandler.viewModel = self
        setupObservers()

        EditStakeholdersViewModel.updatedStakeholderForContractId
            .receive(on: RunLoop.main)
            .delay(for: 1.5, scheduler: RunLoop.main)
            .sink { [weak self] _ in
                Task { await self?.contractStore.fetchContracts() }
                let homeStore: HomeStore = globalAppStateContainer.get()
                Task { await homeStore.fetchQuickActions() }
            }
            .store(in: &cancellables)

        let paymentStore: PaymentStore = globalAppStateContainer.get()
        paymentStore.publisher(for: \.missedPaymentData)
            .map { $0 != nil }
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] hasMissedPayment in
                self?.hasMissedPayment = hasMissedPayment
                self?.updatePaymentsBadge()
            }
            .store(in: &cancellables)

        paymentStore.publisher(for: \.showsPaymentBadge)
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] showsPaymentBadge in
                self?.showsPaymentBadge = showsPaymentBadge
                self?.updatePaymentsBadge()
            }
            .store(in: &cancellables)
    }

    private func handleTabSelection() {
        // The glass tab bar may rebuild its selected-button copy on selection, dropping the dot.
        Task { @MainActor [weak self] in
            self?.updatePaymentsBadge()
        }
        if selectedTab == previousTab,
            let nav = tabBar?.selectedViewController?.children
                .first(where: { $0.isKind(of: UINavigationController.self) }) as? UINavigationController
        {
            if nav.viewControllers.count == 1 {
                if let scrollView = nav.viewControllers.first?.view.firstScrollView() {
                    let topOffset = CGPoint(x: 0, y: -scrollView.adjustedContentInset.top)
                    scrollView.setContentOffset(topOffset, animated: true)
                }
            } else {
                nav.popToRootViewController(animated: true)
            }
        }
    }

    /// A missed payment outranks a charge notice — only one dot fits on the tab.
    private var paymentsBadge: UITabBarController.BadgeDot? {
        if hasMissedPayment { return .red }
        if showsPaymentBadge { return .blue }
        return nil
    }

    private func updatePaymentsBadge() {
        tabBar?.updateBadgeDot(paymentsBadge, forTabTitled: L10n.tabPaymentsTitle)
    }

    private func setupObservers() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(registerForPushNotification),
            name: .registerForPushNotifications,
            object: nil
        )
        NotificationCenter.default.addObserver(self, selector: #selector(chatClosed), name: .chatClosed, object: nil)

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(addonsChanged),
            name: .addonsChanged,
            object: nil
        )

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(tierChanged),
            name: .tierChanged,
            object: nil
        )

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(tierChanged),
            name: .mileageChanged,
            object: nil
        )

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(claimCreated),
            name: .claimCreated,
            object: nil
        )

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(memberContactInfoUpdated),
            name: .memberContactInfoUpdated,
            object: nil
        )

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(openChangeTier),
            name: .openChangeTier,
            object: nil
        )

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(openReviewContactInfo),
            name: .openReviewContactInfo,
            object: nil
        )

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(openEditEmail),
            name: .openEditEmail,
            object: nil
        )

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(petChipIdAdded),
            name: .petChipIdAdded,
            object: nil
        )

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(onOpenMissingPetChipId),
            name: .openMissingPetChipId,
            object: nil
        )

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(startClaim),
            name: .startClaim,
            object: nil
        )

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(openAnalyticsConsent),
            name: .openAnalyticsConsent,
            object: nil
        )
    }

    @objc func addonsChanged() {
        Task {
            let store: CrossSellStore = globalAppStateContainer.get()
            _ = await (
                store.fetchAddonBanners(),
                contractStore.fetchContracts()
            )
        }
        NotificationCenter.default.post(name: .openCrossSell, object: CrossSellInfo(type: .addon))
    }

    func showPayout() {
        Task { [weak self] in
            let paymentStore: PaymentStore = globalAppStateContainer.get()
            await paymentStore.fetchPaymentStatus()
            self?.homeNavigationVm.isPayoutMethodPresented = true
        }
    }

    @objc func openChangeTier(notification: Notification) {
        let contractId = notification.object as? String
        if let contractId, let contract: ContractsCore.Contract = contractStore.contractForId(contractId) {
            isChangeTierPresented = .init(
                source: .betterCoverage,
                contracts: [
                    .init(
                        contractId: contractId,
                        contractDisplayName: contract.currentAgreement?.productVariant.displayName ?? "",
                        contractExposureName: contract.exposureDisplayName
                    )
                ]

            )
        }
    }

    @objc func openReviewContactInfo() {
        isReviewContactInfoPresented = true
    }

    @objc func openEditEmail() {
        isEditEmailPresented = true
    }

    @objc func openAnalyticsConsent() {
        isAnalyticsConsentPresented = true
    }

    @objc func tierChanged() {
        let crossSellStore: CrossSellStore = globalAppStateContainer.get()
        Task {
            await (
                crossSellStore.fetchAddonBanners(),
                contractStore.fetchContracts()
            )
        }
    }

    @objc func memberContactInfoUpdated() {
        let homeStore: HomeStore = globalAppStateContainer.get()
        Task { await homeStore.fetchMemberState() }
    }

    @objc func petChipIdAdded() {
        let homeStore: HomeStore = globalAppStateContainer.get()
        Task { await homeStore.fetchMemberState() }
        Task {
            await delay(1)
            await contractStore.fetchContracts()
        }
    }

    @objc func onOpenMissingPetChipId() {
        openMissingPetChipId()
    }

    func openMissingPetChipId(contractId: String? = nil) {
        var contracts = contractStore.activeContracts.filter(\.missingPetChipId)

        if let contractId {
            contracts = contracts.filter { $0.id == contractId }
        }
        guard !contracts.isEmpty else {
            Toasts.shared.displayToastBar(toast: .init(type: .info, text: L10n.chipIdNoInsurances))
            return
        }
        missingPetChipIdInput = .init(contracts: contracts)
    }

    @objc func claimCreated(notification: Notification) {
        UIApplication.shared.getRootViewController()?.dismiss(animated: true)
        Task { @MainActor in
            selectedTab = 0
            homeNavigationVm.router.popToRoot()
        }
        Task { @MainActor in
            let store: ClaimsStore = globalAppStateContainer.get()
            await store.fetchActiveClaims()

            let profileStore: ProfileStore = globalAppStateContainer.get()
            if profileStore.pushNotificationCurrentStatus() != .authorized {
                askForPushNotification = true
            }
        }
    }

    @objc func registerForPushNotification() {
        Task {
            await UIApplication.shared.appDelegate.registerForPushNotifications()
        }
    }

    @objc func chatClosed() {
        let store: HomeStore = globalAppStateContainer.get()
        Task { await store.fetchChatNotifications() }
    }

    @objc func startClaim(notification: Notification) {
        if let type = notification.object as? StartClaimInputType {
            homeNavigationVm.claimsAutomationStartInput = .init(type: type)
        }
    }

    func handle(notification: Notification) {
        if let url = notification.object as? URL {
            deepLinkHandler.handle(url)
        } else {
            pushNotificationHandler.handle(notification)
        }
    }

    func handleDeepLink(_ deepLinkUrl: URL?) {
        deepLinkHandler.handle(deepLinkUrl)
    }

    func openUrl(url: URL) {
        Task { await contractStore.fetchContracts() }
        let homeStore: HomeStore = globalAppStateContainer.get()
        Task { await homeStore.fetchQuickActions() }
        var urlComponent = URLComponents(url: url, resolvingAgainstBaseURL: false)
        if urlComponent?.scheme == nil {
            urlComponent?.scheme = "https"
        }
        let schema = urlComponent?.scheme
        if let finalUrl = urlComponent?.url {
            if (schema == "https" || schema == "http") && !finalUrl.requiresAuthorization {
                let vc = SFSafariViewController(url: finalUrl)
                vc.modalPresentationStyle = .pageSheet
                vc.preferredControlTintColor = .brand(.primaryText())
                UIApplication.shared.getTopViewController()?.present(vc, animated: true)
            } else {
                if Bundle.main.urlSchemes.contains(schema ?? "") {
                    return
                }
                Task { await Dependencies.urlOpener.open(finalUrl) }
            }
        }
    }

    func handleChangeTier(contractId: String?) {
        pushNotificationHandler.handleChangeTier(contractId: contractId)
    }

    /// Opens the flow for the given contract, or lets the member choose among the contracts that support it.
    func handleChangeMileage(contractId: String?) {
        guard Dependencies.featureFlags().isChangeMileageEnabled else { return }
        let eligibleContracts = contractStore.activeContracts.filter(\.supportsChangeMileage)
        guard !eligibleContracts.isEmpty else {
            Toasts.shared.displayToastBar(toast: .init(type: .info, text: L10n.changeMileageEmptyState))
            return
        }
        if let contract = eligibleContracts.first(where: { $0.id == contractId }) {
            isChangeMileagePresented = .init(contracts: [contract.asChangeMileageContract])
        } else {
            isChangeMileagePresented = .init(contracts: eligibleContracts.map(\.asChangeMileageContract))
        }
    }

    func handleAddon(
        type: AddonBanner.AddonType,
        contractId: String?,
        analyticsOrigin: AddonAnalyticsOrigin? = nil
    ) async {
        await pushNotificationHandler.handleAddon(type: type, contractId: contractId, analyticsOrigin: analyticsOrigin)
    }

    func handleInsuranceEvidence() {
        pushNotificationHandler.handleInsuranceEvidence()
    }

    func handleClaimDetails(claimId: String?) async {
        await pushNotificationHandler.handleClaimDetails(claimId: claimId)
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }
}

extension HomeTab: TrackingViewNameProtocol {
    var nameForTracking: String {
        String(describing: HomeScreen.self)
    }
}

extension UIView {
    /// Recursively finds the first `UIScrollView` in the view hierarchy (breadth-first).
    fileprivate func firstScrollView() -> UIScrollView? {
        if let scrollView = self as? UIScrollView {
            return scrollView
        }
        var queue = subviews
        while !queue.isEmpty {
            let view = queue.removeFirst()
            if let scrollView = view as? UIScrollView {
                return scrollView
            }
            queue.append(contentsOf: view.subviews)
        }
        return nil
    }
}
