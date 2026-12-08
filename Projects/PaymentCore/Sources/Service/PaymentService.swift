import AutomaticLog
import Foundation
import hCore

@MainActor
public class hPaymentService {
    @Inject var client: hPaymentClient

    public init() {}

    @Log(.error)
    public func getPaymentData() async throws -> (upcoming: PaymentData?, ongoing: [PaymentData?]) {
        try await client.getPaymentData()
    }

    @Log(.error)
    public func getPaymentStatusData() async throws -> PaymentStatusData {
        try await client.getPaymentStatusData()
    }

    @Log(.error)
    public func getPaymentNoticeData() async throws -> PaymentNoticeData {
        try await client.getPaymentNoticeData()
    }

    @Log(.error)
    public func getPaymentHistoryData() async throws -> [PaymentHistoryListData] {
        try await client.getPaymentHistoryData()
    }

    @Log(.error)
    public func chargeOutstandingPayment() async throws {
        try await client.chargeOutstandingPayment()
        NotificationCenter.default.post(name: .didChargeOutstandingPayment, object: nil)
    }
    @Log(.error)
    public func setupPaymentMethod(_ type: PaymentMethodSetupType) async throws -> PaymentSetupResult {
        try await client.setupPaymentMethod(type)
    }

    @Log(.error)
    public func getPaymentSetupStatus(orderId: String) async throws -> PaymentSetupResult.PaymentSetupStatus {
        try await client.getPaymentSetupStatus(orderId: orderId)
    }

    @Log(.error)
    public func setDefaultPaymentMethod(_ method: PaymentMethod) async throws {
        try await client.setDefaultPaymentMethod(method)
    }

    @Log(.error)
    public func setDefaultPayoutMethod(_ method: PaymentMethod) async throws {
        try await client.setDefaultPayoutMethod(method)
    }

    @Log(.error)
    public func removePaymentMethod(_ provider: PaymentProvider) async throws {
        try await client.removePaymentMethod(provider)
    }
}
