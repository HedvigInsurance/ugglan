import AppStateContainer
import PaymentCore
import SwiftUI
import hCore
import hCoreUI

struct ChooseDefaultPaymentMethodScreen: View {
    @AppObservedObject var store: PaymentStore
    @Environment(\.dismiss) private var dismiss
    var direction: PaymentDirection = .payin

    @State private var currentDefault: ConnectedPaymentMethod?
    @State private var methodToConfirm: ConnectedPaymentMethod?

    var body: some View {
        hForm {
            PaymentConnectionGraphic(direction: direction, provider: currentDefault?.provider)
                .padding(.vertical, .padding64)
        }
        .hFormAttachToBottom {
            if let data = store.paymentStatusData?.selectableMethods(for: direction) {
                hSection {
                    hRadioOptionList(data, spacing: .padding8) { element in
                        if element.isDefault {
                            PaymentMethodRow(primary: element)
                        } else {
                            PaymentMethodSelectableRow(element, selection: $currentDefault)
                        }
                    }
                }
                .sectionContainerStyle(.transparent)
            }
            hSection {
                VStack(spacing: .padding8) {
                    hButton(.large, .primary, content: .init(title: L10n.generalConfirm)) {
                        methodToConfirm = currentDefault
                    }
                    .disabled(currentDefault == nil)
                    hButton(.large, .ghost, content: .init(title: L10n.generalCancelButton)) {
                        dismiss()
                    }
                }
            }
            .sectionContainerStyle(.transparent)
        }
        .hFormTitle(
            title: .init(.small, .body1, direction.chooseDefaultTitle, alignment: .center),
            subTitle: .init(.small, .body1, direction.chooseDefaultSubtitle, alignment: .center)
        )
        .hFormContentPosition(.compact)
        .detent(
            item: $methodToConfirm,
            presentationStyle: .detent(style: [.height])
        ) { method in
            ConfirmDefaultPaymentMethodScreen(method: method, direction: direction) {
                let store: PaymentStore = globalAppStateContainer.get()
                store.resetPaymentDataFetchedAt()
                methodToConfirm = nil
                dismiss()
                PaymentStore.refreshStatusDetached()
            }
        }
    }
}

extension PaymentDirection {
    fileprivate var chooseDefaultTitle: String {
        switch self {
        case .payin: L10n.paymentPrimaryTitle
        case .payout: L10n.payoutSelectPayoutMethod
        }
    }

    fileprivate var chooseDefaultSubtitle: String {
        switch self {
        case .payin: L10n.paymentPrimarySubtitle
        case .payout: L10n.payoutChooseMethodSubtitle
        }
    }
}

#Preview {
    let store: PaymentStore = globalAppStateContainer.get()
    store.setPaymentStatusData(
        .init(
            status: .active,
            chargingDay: 27,
            defaultPayinMethod: .init(
                status: .active,
                isDefault: true,
                method: .trustly(bankAccount: .init(account: "account", bank: "bank"))
            ),
            payinMethods: [
                .init(
                    status: .active,
                    isDefault: true,
                    method: .trustly(bankAccount: .init(account: "account", bank: "bank"))
                ),
                .init(
                    status: .active,
                    isDefault: false,
                    method: .swish(phoneNumber: "0701231231")
                ),
                .init(
                    status: .pending,
                    isDefault: false,
                    method: .invoice(delivery: .kivra)
                ),
            ],
            defaultPayoutMethod: nil,
            payoutMethods: [],
            availableMethods: [],
            missingConnection: nil,
            layout: .other
        )
    )
    Localization.Locale.currentLocale.send(.en_SE)
    Dependencies.shared.add(module: Module { () -> DateService in DateService() })
    Dependencies.shared.add(module: Module { () -> hPaymentClient in hPaymentClientDemo() })
    return ChooseDefaultPaymentMethodScreen()
}
