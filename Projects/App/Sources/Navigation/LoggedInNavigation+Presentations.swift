import AddonsCore
import AddonsUI
import AppStateContainer
import ChangeMileageCore
import ChangeMileageUI
import ChangeTierUI
import ContractsCore
import ContractsUI
import CrossSellCore
import EditStakeholdersUI
import Forever
import Foundation
import HomeCore
import HomeUI
import InsuranceEvidence
import Onboarding
import ProfileUI
import SwiftUI
import TerminateContractsUI
import TravelCertificateUI
import hCore
import hCoreUI

extension View {
    func handleLoggedInPresentations(with vm: LoggedInNavigationViewModel) -> some View {
        modifier(LoggedInPresentations(vm: vm))
    }
}

struct LoggedInPresentations: ViewModifier {
    @Bindable var vm: LoggedInNavigationViewModel
    private let contractStore: ContractStore = globalAppStateContainer.get()

    func body(content: Content) -> some View {
        content
            .modally(
                presented: $vm.isTravelInsurancePresented,
                options: .constant(.alwaysOpenOnTop)
            ) {
                TravelCertificateNavigation(
                    vm: vm.travelCertificateNavigationVm,
                    infoButtonPlacement: .leading,
                    useOwnNavigation: true
                )
                .handleEditStakeholders(
                    with: vm.travelCertificateNavigationVm.editStakeholdersVm
                )
            }
            .modally(
                presented: $vm.isInsuranceEvidencePresented,
                options: .constant(.alwaysOpenOnTop),
                tracking: nil
            ) {
                InsuranceEvidenceNavigation()
            }

            .modally(
                item: $vm.isMoveContractPresented,
                options: .constant(.alwaysOpenOnTop)
            ) { source in
                HandleMoving(source: source)
            }
            .modally(
                item: $vm.isChangeTierPresented,
                options: .constant(.alwaysOpenOnTop),
                tracking: nil
            ) { changeTierInput in
                ChangeTierNavigation(input: changeTierInput)
            }
            .modally(
                item: $vm.isChangeMileagePresented,
                options: .constant(.alwaysOpenOnTop),
                tracking: nil
            ) { changeMileageInput in
                ChangeMileageNavigation(input: changeMileageInput)
            }
            .handleAddons(input: $vm.isAddonPresented)
            .handleMissingChipIds(input: $vm.missingPetChipIdInput)
            .handleOnboarding()
            .handleTerminateInsurance(vm: vm.terminateInsuranceVm) {
                dismissType in
                switch dismissType {
                case .done:
                    Task { await contractStore.fetchContracts() }
                    let homeStore: HomeStore = globalAppStateContainer.get()
                    Task { await homeStore.fetchQuickActions() }
                case .chat:
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                        NotificationCenter.default.post(name: .openChat, object: ChatType.newConversation)
                    }
                case let .openFeedback(url):
                    vm.openUrl(url: url)
                case .changeTierFoundBetterPriceStarted, .changeTierMissingCoverageAndTermsStarted:
                    break
                }
            }
            .modally(
                presented: $vm.isEuroBonusPresented,
                options: .constant(.alwaysOpenOnTop)
            ) {
                EuroBonusNavigation(useOwnNavigation: true)
            }
            .detent(
                item: $vm.isFaqTopicPresented,
                presentationStyle: .detent(style: [.large]),
                options: .constant(.alwaysOpenOnTop)
            ) { topic in
                HelpCenterTopicNavigation(topic: topic)
            }
            .detent(
                item: $vm.isFaqPresented,
                presentationStyle: .detent(style: [.large]),
                options: .constant(.alwaysOpenOnTop)
            ) { question in
                HelpCenterQuestionNavigation(question: question)
            }
    }
}
