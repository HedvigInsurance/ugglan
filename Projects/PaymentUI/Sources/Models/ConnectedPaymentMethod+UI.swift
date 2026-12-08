import PaymentCore
import hCore
import hCoreUI

extension ConnectedPaymentMethod {
    private var title: String {
        switch method {
        case .trustly:
            L10n.myPaymentBankRowLabel
        case .nordea:
            L10n.bankPayoutMethodCardTitle
        case .swish:
            "Swish"
        case .invoice(let delivery):
            switch delivery {
            case .kivra, nil: "Kivra"
            case .email: L10n.emailRowTitle
            case .unknown: ""
            }
        case .unknown:
            ""
        }
    }

    private var titleForMissedPayment: String {
        switch method {
        case .trustly:
            L10n.bankPayoutMethodCardTitle
        default:
            title
        }
    }

    private var info: String {
        switch method {
        case .trustly, .nordea:
            method.bankAccount?.account ?? ""
        case .swish(let phoneNumber):
            phoneNumber ?? ""
        case .invoice:
            provider.payoutTitle
        case .unknown:
            ""
        }
    }

    private var subtitle: String? {
        switch method {
        case .trustly, .nordea:
            method.bankAccount.map { "\($0.bank) \($0.account)" }
        case .swish(let phoneNumber):
            phoneNumber
        case .invoice, .unknown:
            nil
        }
    }

    var item: ItemModel {
        .init(title: title, subTitle: isPending ? L10n.paymentMethodPendingStatusLabel : subtitle)
    }

    var missedPaymentRow: (label: String, value: String) {
        (titleForMissedPayment, info)
    }

    var paymentInProgressDescription: String {
        switch provider {
        case .swish:
            L10n.paymentsPaymentInProgressSwishDescription
        case .trustly:
            L10n.paymentsPaymentInProgressTrustlyDescription
        case .nordea, .invoice, .unknown:
            L10n.paymentsPaymentInProgressDescription
        }
    }
}

extension Sequence where Element == ConnectedPaymentMethod {
    /// Sorted alphabetically by the title shown for `direction`.
    func sortedForDisplay(direction: PaymentDirection) -> [ConnectedPaymentMethod] {
        sorted { lhs, rhs in
            lhs.provider.title(for: direction)
                .localizedStandardCompare(rhs.provider.title(for: direction)) == .orderedAscending
        }
    }
}
