import AddonsCore
import AddonsUI
import AppStateContainer
import ChangeMileageCore
import ChangeMileageUI
import ChangeTierUI
import ContractsCore
import EditStakeholdersCore
import EditStakeholdersUI
import Foundation
import SafariServices
import SwiftUI
import TerminateContractsCore
import TerminateContractsUI
import hCore
import hCoreUI

public struct ContractsNavigation<Content: View>: View {
    @Bindable var contractsNavigationVm: ContractsNavigationViewModel
    @ViewBuilder var redirect: (_ type: RedirectType) -> Content
    var redirectAction: (_ action: RedirectAction) -> Void
    private let contractStore: ContractStore = globalAppStateContainer.get()
    public init(
        contractsNavigationVm: ContractsNavigationViewModel,
        @ViewBuilder redirect: @escaping (_ type: RedirectType) -> Content,
        redirectAction: @escaping (_ type: RedirectAction) -> Void
    ) {
        self.contractsNavigationVm = contractsNavigationVm
        self.redirect = redirect
        self.redirectAction = redirectAction
    }

    public var body: some View {
        hNavigationStack(router: contractsNavigationVm.contractsRouter, tracking: self) {
            Contracts(showTerminated: false)
                .environment(contractsNavigationVm)
                .navigationTitle(L10n.InsurancesTab.title)
                .routerDestination(for: ContractsCore.Contract.self) { contract in
                    ContractDetail(id: contract.id)
                        .environment(contractsNavigationVm)
                        .navigationTitle(contract.currentAgreement?.productVariant.displayName ?? "")
                }
                .routerDestination(for: ContractDetailRoute.self) { route in
                    ContractDetail(id: route.contract.id, initialTab: route.initialTab)
                        .environment(contractsNavigationVm)
                        .navigationTitle(route.contract.currentAgreement?.productVariant.displayName ?? "")
                }
                .routerDestination(for: ContractsRouterType.self) { type in
                    switch type {
                    case .terminatedContracts:
                        Contracts(showTerminated: true)
                            .environment(contractsNavigationVm)
                    }
                }
        }
        .disabled(contractsNavigationVm.isAddonPresented != nil)
        .detent(
            item: $contractsNavigationVm.insurableLimit,
            presentationStyle: .detent(style: [.height])
        ) { insurableLimit in
            InfoView(
                infoViewModel: .init(
                    title: insurableLimit.label,
                    description: insurableLimit.description
                )
            )
        }
        .detent(
            item: $contractsNavigationVm.document,
            presentationStyle: .detent(style: [.large]),
            options: .constant(.alwaysOpenOnTop)
        ) { document in
            redirect(.pdf(document: document))
        }
        .detent(
            item: $contractsNavigationVm.changeYourInformationContract,
            presentationStyle: .detent(style: [.height])
        ) { contract in
            EditContractScreen(
                editTypes: EditType.getTypes(for: contract),
                isPaymentProtection: contract.typeOfContract.isPaymentProtection,
                onSelectedType: { selectedType in
                    contractsNavigationVm.changeYourInformationContract = nil
                    switch selectedType {
                    case .coInsured:
                        let configContract: StakeholdersConfig = .init(
                            contract: contract,
                            stakeholderType: .coInsured,
                            fromInfoCard: false
                        )
                        contractsNavigationVm.editStakeholdersVm.start(fromContract: configContract)
                    case .coOwners:
                        let configContract: StakeholdersConfig = .init(
                            contract: contract,
                            stakeholderType: .coOwner,
                            fromInfoCard: false
                        )
                        contractsNavigationVm.editStakeholdersVm.start(fromContract: configContract)
                    case .changeTier:
                        contractsNavigationVm.changeTierInput = .contractWithSource(
                            data: .init(
                                source: .changeTier,
                                contractId: contract.id,
                                typeOfContract: contract.typeOfContract
                            )
                        )
                    case .changeMileage:
                        contractsNavigationVm.changeMileageInput = .init(contracts: [contract.asChangeMileageContract])
                    case .cancellation:
                        contractsNavigationVm.startTermination(for: contract)
                    case .changeAddress:
                        contractsNavigationVm.isChangeAddressPresented = true
                    case .removeAddons:
                        contractsNavigationVm.isRemoveAddonPresented = .init(
                            contractInfo: contract.asAddonContractInfo,
                            preselectedAddons: []
                        )
                    }
                }
            )
            .navigationTitle(L10n.contractChangeInformationTitle)
            .embededInNavigation(options: [.navigationType(type: .large)], tracking: ContractsDetentType.editContract)
        }
        .modally(presented: $contractsNavigationVm.isChangeAddressPresented) {
            redirect(.movingFlow)
        }
        .modally(item: $contractsNavigationVm.changeTierInput) { input in
            redirect(.changeTier(input: input))
        }
        .modally(item: $contractsNavigationVm.changeMileageInput) { input in
            ChangeMileageNavigation(input: input)
        }
        .handleAddons(input: $contractsNavigationVm.isAddonPresented, options: .constant([]))
        .detent(
            item: $contractsNavigationVm.insuranceUpdate,
            presentationStyle: .detent(style: [.height])
        ) { agreement in
            UpcomingChangesScreen(
                agreement: agreement
            )
            .navigationTitle(L10n.InsuranceDetails.updateDetailsSheetTitle)
            .embededInNavigation(
                options: [.navigationType(type: .large), .extendedNavigationWidth],
                tracking: ContractsDetentType.upcomingChanges
            )
            .environment(contractsNavigationVm)
        }
        .handleRemoveAddons(input: $contractsNavigationVm.isRemoveAddonPresented)
        .detent(item: $contractsNavigationVm.addonActionPresented) { addonAction in
            AddonActionSheet(
                addonAction: addonAction,
                contractsNavigationVm: contractsNavigationVm
            )
        }
        .handleMissingChipIds(input: $contractsNavigationVm.missingPetChipIdInput)
        .handleTerminateInsurance(
            vm: contractsNavigationVm.terminateInsuranceVm
        ) { dismissType in
            redirectAction(.termination(action: dismissType))
            switch dismissType {
            case .done, .chat, .openFeedback:
                Task { await contractStore.fetchContracts() }
                contractsNavigationVm.contractsRouter.popToRoot()
            case .changeTierFoundBetterPriceStarted, .changeTierMissingCoverageAndTermsStarted:
                break
            }
        }
    }
}

@MainActor
@Observable
public class ContractsNavigationViewModel {
    public let contractsRouter = NavigationRouter()
    let terminateInsuranceVm = TerminateInsuranceViewModel()

    public var insurableLimit: InsurableLimits?
    public var document: hPDFDocument?
    public var editStakeholderConfig: StakeholdersConfig?
    public var editStakeholderMissingAlert: StakeholdersConfig?
    public var missingPetChipIdInput: MissingPetChipIdInput?
    public var changeYourInformationContract: ContractsCore.Contract?
    public var insuranceUpdate: ContractsCore.Agreement?
    public var isChangeAddressPresented = false
    public var changeTierInput: ChangeTierInput?
    public var changeMileageInput: ChangeMileageInput?
    public var isAddonPresented: ChangeAddonInput?
    public var isRemoveAddonPresented: RemoveAddonInput?
    public var addonActionPresented: AddonAction?
    public var isActiveTab = false

    public let editStakeholdersVm = EditStakeholdersViewModel(
        existingStakeholders: globalAppStateContainer.get(ContractStore.self)
    )

    public init() {}

    func startTermination(for contract: ContractsCore.Contract) {
        let config = TerminationConfirmConfig(contract: contract)
        Task {
            do {
                try await terminateInsuranceVm.start(with: [config])
            } catch let exception {
                Toasts.shared.displayToastBar(
                    toast: .init(type: .error, text: exception.localizedDescription)
                )
            }
        }
    }
}

public enum RedirectType {
    case chat
    case movingFlow
    case pdf(document: hPDFDocument)
    case changeTier(input: ChangeTierInput)
}

public enum RedirectAction {
    case termination(action: DismissTerminationAction)
}

enum ContractsRouterType {
    case terminatedContracts
}

/// Opens a contract's details on a given tab.
public struct ContractDetailRoute: Hashable {
    let contract: ContractsCore.Contract
    let initialTab: ContractDetailsViews

    public init(contract: ContractsCore.Contract, initialTab: ContractDetailsViews) {
        self.contract = contract
        self.initialTab = initialTab
    }
}

extension ContractDetailRoute: TrackingViewNameProtocol {
    public var nameForTracking: String {
        contract.nameForTracking
    }
}

extension ContractsRouterType: TrackingViewNameProtocol, NavigationTitleProtocol {
    var nameForTracking: String {
        switch self {
        case .terminatedContracts:
            return "Terminated Contracts"
        }
    }

    var navigationTitle: String? {
        L10n.InsurancesTab.cancelledInsurancesTitle
    }
}

extension TerminationConfirmConfig {
    public init(
        contract: ContractsCore.Contract
    ) {
        self.init(
            contractId: contract.id,
            contractDisplayName: contract.currentAgreement?.productVariant.displayName ?? "",
            contractExposureName: contract.exposureDisplayName,
            activeFrom: contract.currentAgreement?.agreementDate.activeFrom,
            typeOfContract: TypeOfContract.resolve(
                for: contract.currentAgreement?.productVariant.typeOfContract ?? ""
            ),
            supportsWithdrawal: contract.supportsWithdrawal,
            supportsTermination: contract.supportsTermination
        )
    }
}

private enum ContractsDetentType: TrackingViewNameProtocol {
    public var nameForTracking: String {
        switch self {
        case .editContract:
            return .init(describing: EditContractScreen.self)
        case .upcomingChanges:
            return .init(describing: UpcomingChangesScreen.self)
        }
    }

    case editContract
    case upcomingChanges
}

public struct MissingPetChipIdInput: Equatable {
    let contracts: [ContractsCore.Contract]
    public init(contracts: [ContractsCore.Contract]) {
        self.contracts = contracts
    }
}

extension ContractsNavigation: TrackingViewNameProtocol {
    public var nameForTracking: String {
        .init(describing: Contracts.self)
    }
}

extension ContractsCore.Contract: @retroactive NavigationTitleProtocol {
    public var navigationTitle: String? {
        currentAgreement?.productVariant.displayName ?? ""
    }
}
