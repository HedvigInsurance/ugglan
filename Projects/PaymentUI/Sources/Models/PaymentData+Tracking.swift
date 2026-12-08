import PaymentCore
import hCore
import hCoreUI

// `TrackingViewNameProtocol` lives in hCoreUI, which PaymentCore doesn't link, so the Core models pick up
// their tracking names here.

extension PaymentData: @retroactive TrackingViewNameProtocol {
    public var nameForTracking: String {
        .init(describing: PaymentDetailsView.self)
    }
}

extension MissedPaymentData: @retroactive TrackingViewNameProtocol {
    public var nameForTracking: String {
        L10n.paymentsPaymentOverdueTitle
    }
}
