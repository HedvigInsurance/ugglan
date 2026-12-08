import AppStateContainer
import PaymentCore
import SwiftUI
import hCore
import hCoreUI

struct PayoutChangeMethodScreen: View {
    @AppObservedObject var store: PaymentStore
    @Environment(NavigationRouter.self) var router
    @State private var paymentMethodRouter = NavigationRouter()
    @State private var selected: PaymentProvider?
    @State private var showConnectPayoutMethod: PaymentProvider?
    @State private var connectedProvider: PaymentProvider?

    var body: some View {
        PaymentConnectFlowView(
            direction: .payout,
            methods: store.paymentStatusData?.availablePayoutMethods ?? [],
            title: formTitle,
            connectTitle: L10n.generalContinueButton,
            selected: $selected,
            connectedProvider: connectedProvider,
            onConnect: { showConnectPayoutMethod = selected },
            onCancel: { router.dismiss() },
            onContinue: { router.dismiss() }
        )
        .task {
            // Reached straight from a deep link as well as from the payout screen, so the list
            // can't assume someone else has already fetched the status.
            if store.paymentStatusData == nil {
                await store.fetchPaymentStatus()
            }
        }
        .detent(
            item: $showConnectPayoutMethod,
            presentationStyle: showConnectPayoutMethod?.payoutSetupPresentationStyle ?? .detent(style: [.large]),
            options: .constant(showConnectPayoutMethod?.payoutSetupPresentationOptions ?? [])
        ) { paymentProvider in
            let onSuccess = {
                PaymentStore.refreshStatusDetached()
                paymentMethodRouter.dismiss()
                connectedProvider = paymentProvider
            }
            switch paymentProvider {
            case .nordea:
                NordeaPayoutSetupScreen(onSuccess: onSuccess)
                    .navigationTitle(PaymentProvider.nordea.payoutTitle)
                    .embededInNavigation(router: paymentMethodRouter, tracking: PaymentProvider.nordea)
            case .swish:
                SwishPayoutSetupScreen(onSuccess: onSuccess)
                    .navigationTitle(PaymentProvider.swish.payoutTitle)
                    .embededInNavigation(router: paymentMethodRouter, tracking: PaymentProvider.swish)
            case .trustly:
                DirectDebitSetup(router: paymentMethodRouter, onSuccess: onSuccess)
            case .invoice, .unknown:
                UpdateAppScreen() {}
                    .withAlertDismiss()
            }
        }
    }

    private var formTitle: hTitle {
        .init(
            .navigationLike,
            .body1,
            connectedProvider == nil ? L10n.payoutSelectPayoutMethod : L10n.paymentPayoutBankSuccessTitle,
            alignment: .center
        )
    }
}

extension View {
    func handleChangePayoutMethod(presented: Binding<Bool>) -> some View {
        detent(
            presented: presented,
            presentationStyle: .detent(style: [.height]),
            options: .constant(.alwaysOpenOnTop)
        ) {
            PayoutChangeMethodScreen()
                .hFormContentPosition(.compact)
                .embededInNavigation(
                    options: [.navigationBarHidden],
                    tracking: String(describing: PayoutChangeMethodScreen.self)
                )
        }
    }
}

#Preview {
    PayoutChangeMethodScreen()
        .onAppear {
            let store: PaymentStore = globalAppStateContainer.get()
            store.setPaymentStatusData(
                .init(
                    status: .active,
                    chargingDay: nil,
                    defaultPayinMethod: nil,
                    payinMethods: [],
                    defaultPayoutMethod: nil,
                    payoutMethods: [],
                    availableMethods: [
                        .init(provider: .nordea, supportsPayin: false, supportsPayout: true),
                        .init(provider: .swish, supportsPayin: false, supportsPayout: true),
                        .init(provider: .trustly, supportsPayin: true, supportsPayout: true),
                    ],
                    missingConnection: .payout,
                    layout: .other
                )
            )
        }
}

@MainActor
extension PaymentProvider: @retroactive TrackingViewNameProtocol, @retroactive NavigationTitleProtocol {
    public var nameForTracking: String {
        switch self {
        case .trustly:
            String(describing: DirectDebitSetup.self)
        case .swish:
            String(describing: SwishPayoutSetupScreen.self)
        case .nordea:
            String(describing: NordeaPayoutSetupScreen.self)
        case .invoice:
            String(describing: UpdateAppScreen.self)
        case .unknown:
            String(describing: UpdateAppScreen.self)
        }
    }

    public var navigationTitle: String? {
        payoutTitle
    }
}
