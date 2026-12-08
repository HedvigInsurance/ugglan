import CampaignCore
import Foundation
import hCore

public struct PaymentData: Codable, Equatable, Hashable, Sendable, Identifiable {
    public let id: String
    public let payment: PaymentStack
    public let status: PaymentStatus
    public let contracts: [ContractPaymentDetails]
    public let referralDiscount: Discount?
    public let amountPerReferral: MonetaryAmount
    public let payinMethod: ConnectedPaymentMethod?
    // had to add as an array since we can't nest same struct type here
    public let addedToThePayment: [PaymentData]?
    public var showStatusInfo: Bool
    public init(
        id: String,
        payment: PaymentStack,
        status: PaymentStatus,
        contracts: [ContractPaymentDetails],
        referralDiscount: Discount?,
        amountPerReferral: MonetaryAmount,
        payinMethod: ConnectedPaymentMethod?,
        addedToThePayment: [PaymentData]?,
        showStatusInfo: Bool = true
    ) {
        self.id = id
        self.payment = payment
        self.status = status
        self.contracts = contracts
        self.referralDiscount = referralDiscount
        self.amountPerReferral = amountPerReferral
        self.payinMethod = payinMethod
        self.addedToThePayment = addedToThePayment
        self.showStatusInfo = showStatusInfo
    }

    public struct PaymentStack: Codable, Equatable, Hashable, Sendable {
        public let gross: MonetaryAmount
        public let net: MonetaryAmount
        public let carriedAdjustment: MonetaryAmount?
        public let settlementAdjustment: MonetaryAmount?
        public let date: ServerBasedDate

        public init(
            gross: MonetaryAmount,
            net: MonetaryAmount,
            carriedAdjustment: MonetaryAmount?,
            settlementAdjustment: MonetaryAmount?,
            date: ServerBasedDate
        ) {
            self.gross = gross
            self.net = net
            self.carriedAdjustment = carriedAdjustment
            self.settlementAdjustment = settlementAdjustment
            self.date = date
        }
    }

    public enum PaymentStatus: Codable, Equatable, Hashable, Sendable {
        case upcoming
        case success
        case pending
        case failedForPrevious(from: ServerBasedDate, to: ServerBasedDate)
        case addedtoFuture(date: ServerBasedDate)
        case unknown

        public enum PaymentStatusAction: Codable, Equatable, Hashable {
            public static func == (_: PaymentStatusAction, _: PaymentStatusAction) -> Bool {
                false
            }

            case viewAddedToPayment
        }

        public var hasFailed: Bool {
            switch self {
            case .addedtoFuture:
                return true
            case .success, .pending, .failedForPrevious, .upcoming, .unknown:
                return false
            }
        }
    }

    public struct ContractPaymentDetails: Codable, Equatable, Identifiable, Hashable, Sendable {
        public let id: String
        public let title: String
        public let subtitle: String?
        public let netAmount: MonetaryAmount
        public let grossAmount: MonetaryAmount
        public let periods: [PeriodInfo]
        public let priceBreakdown: [PriceBreakdownItem]
        public init(
            id: String,
            title: String,
            subtitle: String?,
            netAmount: MonetaryAmount,
            grossAmount: MonetaryAmount,
            periods: [PeriodInfo],
            priceBreakdown: [PriceBreakdownItem]
        ) {
            self.id = id
            self.title = title
            self.subtitle = subtitle
            self.netAmount = netAmount
            self.grossAmount = grossAmount
            self.periods = periods
            self.priceBreakdown = priceBreakdown
        }
    }

    public struct PriceBreakdownItem: Codable, Equatable, Identifiable, Hashable, Sendable {
        public let id: String
        public let displayTitle: String
        public let amount: MonetaryAmount

        public init(displayTitle: String, amount: MonetaryAmount) {
            self.id = displayTitle
            self.displayTitle = displayTitle
            self.amount = amount
        }
    }

    public struct PeriodInfo: Codable, Equatable, Identifiable, Hashable, Sendable {
        public let id: String
        public let from: ServerBasedDate
        public let to: ServerBasedDate
        public let amount: MonetaryAmount
        public let isOutstanding: Bool
        public let desciption: String?

        public init(
            id: String,
            from: ServerBasedDate,
            to: ServerBasedDate,
            amount: MonetaryAmount,
            isOutstanding: Bool,
            desciption: String?
        ) {
            self.id = id
            self.from = from
            self.to = to
            self.amount = amount
            self.isOutstanding = isOutstanding
            self.desciption = desciption
        }

        @MainActor
        public var fromToDate: String {
            "\(from.displayDateShort) - \(to.displayDateShort)"
        }
    }
}
