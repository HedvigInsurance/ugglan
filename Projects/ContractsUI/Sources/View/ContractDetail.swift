import AppStateContainer
import Combine
import ContractsCore
import Foundation
import SwiftUI
@_spi(Advanced) import SwiftUIIntrospect
import hCore
import hCoreUI

public enum ContractDetailsViews: String, CaseIterable, Identifiable, Sendable {
    case overview
    case coverage
    case details

    /// Maps the `destination` query parameter of the contract deep link, shared with the Android app.
    /// A missing or unknown value opens `overview`, so the link still lands on the contract.
    public init(deepLinkDestination: String?) {
        switch deepLinkDestination?.trimmingCharacters(in: .whitespaces).lowercased() {
        case "coverage": self = .coverage
        case "documents": self = .details
        default: self = .overview
        }
    }

    public var id: String { rawValue }
    var title: String {
        switch self {
        case .overview: return L10n.InsuranceDetailsView.tab1Title
        case .coverage: return L10n.InsuranceDetailsView.tab2Title
        case .details: return L10n.InsuranceDetailsView.tab3Title
        }
    }
}

public struct ContractDetail: View {
    @AppObservedObject var store: ContractStore
    @Environment(NavigationRouter.self) var navigationRouter
    var id: String

    @State var scrollableSegmentedViewModel: ScrollableSegmentedViewModel

    public init(
        id: String,
        initialTab: ContractDetailsViews = .overview
    ) {
        self.id = id
        _scrollableSegmentedViewModel = State(
            initialValue: ScrollableSegmentedViewModel(
                pageModels: ContractDetailsViews.allCases.compactMap { .init(id: $0.id, title: $0.title) },
                currentId: initialTab.id
            )
        )
    }

    public var body: some View {
        if let contract = store.contractForId(id) {
            hForm {
                VStack(spacing: 0) {
                    hSection {
                        ContractRow(contract: contract)
                    }
                    decommissionedInfoView
                    ScrollableSegmentedView(
                        vm: scrollableSegmentedViewModel,
                        contentFor: { id in
                            Group {
                                switch ContractDetailsViews(rawValue: id) {
                                case .coverage:
                                    ContractCoverageView(id: contract.id)
                                case .details:
                                    ContractDocumentsView(id: contract.id)
                                case .overview:
                                    ContractInformationView(id: contract.id)
                                case .none:
                                    EmptyView()
                                }
                            }
                        }
                    )
                    .padding(.bottom, .padding8)
                }
                .sectionContainerStyle(.transparent)
                .padding(.top, .padding8)
                Spacer(minLength: 0)
            }
        } else {
            EmptyView()
                .onAppear { [weak navigationRouter] in
                    navigationRouter?.popToRoot()
                }
        }
    }

    @ViewBuilder
    private var decommissionedInfoView: some View {
        if let contract = store.contractForId(id) {
            if (TypeOfContract.isDecommisioned(
                for: contract.currentAgreement?.productVariant.typeOfContract ?? ""
            )) {
                hSection {
                    InfoCard(text: L10n.insuranceDetailsDecommissionInfo, type: .info)
                }
                .padding(.vertical, .padding8)
            } else {
                Spacing(height: Float(.padding16))
            }
        }
    }
}
