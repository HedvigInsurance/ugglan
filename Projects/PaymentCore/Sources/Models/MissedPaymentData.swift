import hCore

public struct MissedPaymentData: Codable, Equatable, Sendable, Hashable, Identifiable {
    public var id: String { paymentData.id }

    public let paymentData: PaymentData
    public let paymentMethodData: ConnectedPaymentMethod

    public init(paymentData: PaymentData, paymentMethodData: ConnectedPaymentMethod) {
        self.paymentData = paymentData
        self.paymentMethodData = paymentMethodData
    }
}
