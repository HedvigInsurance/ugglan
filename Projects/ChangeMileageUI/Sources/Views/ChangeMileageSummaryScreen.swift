import ChangeMileageCore
import SwiftUI
import hCore
import hCoreUI

struct ChangeMileageSummaryScreen: View {
    let vm: ChangeMileageViewModel
    @Environment(ChangeMileageNavigationViewModel.self) var navigationVm

    var body: some View {
        QuoteSummaryScreen(
            quoteSummary: vm.asQuoteSummary(),
            confirmButtonTitle: L10n.confirmChangesTitle,
            onDocumentTap: { _ in /* Mileage quotes have no documents */ }
        ) { [weak vm, weak navigationVm] in
            navigationVm?.router.push(ChangeMileageRouterActionsWithoutBackButton.processing)
            vm?.commit()
        }
    }
}

extension ChangeMileageViewModel {
    func asQuoteSummary() -> QuoteSummary {
        let activationDate = intent?.activationDate
        let contracts: [QuoteSummary.ContractInfo] =
            selectedQuote.map { quote in
                [
                    .init(
                        id: contract.contractId,
                        title: contract.displayName,
                        subtitle: L10n.changeAddressActivationDate(activationDate?.displayDateDDMMMYYYYFormat ?? ""),
                        premium: quote.totalCost.premium,
                        documents: [],
                        displayItems: quote.displayItems.map {
                            .init(title: $0.title, value: $0.value, previousValue: $0.previousValue)
                        },
                        insuranceLimits: [],
                        typeOfContract: contract.typeOfContract,
                        priceBreakdownItems: priceBreakdownItems(for: quote),
                        previousPremium: intent?.currentTotalCost
                    )
                ]
            } ?? []

        let totalPrice: QuoteSummary.TotalPrice =
            if let current = intent?.currentTotalCost.net, let new = selectedQuote?.totalCost.premium.net {
                .comparison(old: current, new: new)
            } else {
                .none
            }

        return QuoteSummary(contracts: contracts, activationDate: activationDate, totalPrice: totalPrice)
    }

    private func priceBreakdownItems(for quote: MileageQuote) -> [QuoteDisplayItem] {
        let discounts: [QuoteDisplayItem] = quote.totalCost.discounts.map {
            .init(title: $0.displayName, value: $0.displayValue)
        }
        return [.init(title: contract.displayName, value: quote.totalCost.premium.gross.formattedAmountPerMonth)]
            + discounts
    }
}
