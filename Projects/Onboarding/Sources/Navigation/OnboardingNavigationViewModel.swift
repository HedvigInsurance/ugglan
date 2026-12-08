import AppStateContainer
import Combine
import ContractsCore
import ContractsUI
import CrossSellCore
import EditStakeholdersCore
import EditStakeholdersUI
import PaymentCore
import SwiftUI
import hCore
import hCoreUI

@MainActor
@Observable
class OnboardingNavigationViewModel {
    let router = NavigationRouter()
    let onboardingService = OnboardingService()
    let editStakeholdersVm: EditStakeholdersViewModel
    var steps: [OnboardingStep] = [
        .welcome
    ]
    {
        didSet {
            progress = .init(currentStep: progress.currentStep, totalSteps: steps.count)
        }
    }
    var progress = StepProgressModel(currentStep: 0, totalSteps: 0)

    var missingPetChipIdInput: MissingPetChipIdInput?
    @ObservationIgnored private var routeCountCancellable: AnyCancellable?

    init() {
        let contractStore: ContractStore = globalAppStateContainer.get()
        editStakeholdersVm = .init(existingStakeholders: contractStore)
        // Replays the current value on subscribe, so this also sets the initial progress.
        routeCountCancellable = publisher(for: \.router.routeTypes)
            .sink { [weak self] _ in
                self?.updateProgress()
            }
    }

    func advance(after step: OnboardingStep) {
        guard let index = steps.firstIndex(where: { $0.matches(step) }), index + 1 < steps.count else {
            router.dismiss()
            OnboardingPresentationState.hasSeenOnboarding = true
            return
        }
        router.push(steps[index + 1])
    }

    func updateProgress() {
        let index = router.routeTypes.count
        withAnimation { progress = .init(currentStep: index + 1, totalSteps: steps.count) }
    }
}

// MARK: - Co-insured & co-owner steps
extension OnboardingNavigationViewModel {
    /// A stakeholder was added for `contractId` — clear `missingData` on that contract in
    /// the matching step, so the screen (which reads its contracts from `steps`) shows the
    /// added checkmark.
    func markStakeholderAdded(contractId: String, type: StakeholderType) {
        steps = steps.map { step in
            switch (type, step) {
            case let (.coInsured, .coInsured(contracts)):
                return .coInsured(contracts: contracts.markingAdded(contractId: contractId))
            case let (.coOwner, .coOwners(contracts)):
                return .coOwners(contracts: contracts.markingAdded(contractId: contractId))
            default:
                return step
            }
        }
    }
}

// MARK: - Pet chip id step
extension OnboardingNavigationViewModel {
    /// A pet chip id was added for `contractId` — clear `missingData` on that contract
    /// in the step, so the screen (which reads its contracts from `steps`) shows the
    /// added checkmark.
    func markPetChipIdAdded(_ model: PetIdAddedModel) {
        steps = steps.map { step in
            guard case let .petChipIds(contracts) = step else { return step }
            return .petChipIds(contracts: contracts.markingAdded(contractId: model.contractId, addedInfo: model.chipId))
        }
    }
}

// MARK: - Connect-payment step
extension OnboardingNavigationViewModel {
    var connectedPaymentProvider: PaymentProvider? {
        for case let .connectPayment(provider) in steps { return provider }
        return nil
    }

    func markPaymentConnected(provider: PaymentProvider) {
        steps = steps.map { step in
            guard case .connectPayment = step else { return step }
            return .connectPayment(connectedProvider: provider)
        }
    }
}

// MARK: - Cross-sell step
extension OnboardingNavigationViewModel {
    /// The cross-sells carried by the `.crossSell` step, if present.
    var crossSells: [CrossSell] {
        for step in steps {
            if case let .crossSell(crossSells) = step { return crossSells }
        }
        return []
    }

    /// Refresh the cross-sells on the `.crossSell` step — they may have changed since the
    /// step list was computed. Keeps the existing cross-sells on failure or an empty result,
    /// so the screen never goes blank mid-view.
    func fetchCrossSells() async {
        guard let crossSells = try? await onboardingService.getCrossSells(), !crossSells.isEmpty else { return }
        steps = steps.map { step in
            guard case .crossSell = step else { return step }
            return .crossSell(crossSells)
        }
    }
}

extension [OnboardingContract] {
    fileprivate func markingAdded(contractId: String, addedInfo: String? = nil) -> [OnboardingContract] {
        map { contract in
            var contract = contract
            if contract.id == contractId {
                contract.missingData = false
                contract.addedInfo = addedInfo
            }
            return contract
        }
    }
}
