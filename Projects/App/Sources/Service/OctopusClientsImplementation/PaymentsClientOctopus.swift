import AppStateContainer
import CampaignCore
import Environment
import Foundation
import PaymentCore
import hCore
import hGraphQL

extension GraphQLEnum<OctopusGraphQL.MemberPaymentMethodStatus> {
    var asPayinMethodStatus: PayinMethodStatus {
        switch self {
        case let .case(t):
            switch t {
            case .active:
                return .active
            case .pending:
                return .pending
            }
        case .unknown:
            return .unknown
        }
    }
}

@MainActor
extension PaymentStatusData {
    init(data: OctopusGraphQL.PaymentMethodsQuery.Data) {
        let paymentMethods = data.currentMember.paymentMethods
        let missingConnection = PaymentCore.MissingPaymentConnection(graphQL: paymentMethods.missingConnection)

        let defaultPayinFragment =
            paymentMethods.defaultPayinMethod?.fragments.memberPaymentMethodFragment
            ?? paymentMethods.payinMethods.first(where: { $0.fragments.memberPaymentMethodFragment.isDefault })?
            .fragments.memberPaymentMethodFragment

        let missedPaymentsTerminationDate = data.currentMember.activeContracts
            .filter(\.terminationDueToMissedPayments)
            .compactMap { $0.terminationDate?.localDateToDate }
            .min()?
            .displayDateDDMMMYYYYFormat

        let status: PayinMethodStatus = {
            if let date = missedPaymentsTerminationDate { return .terminatingDueToMissedPayments(date: date) }
            if let defaultPayin = defaultPayinFragment { return defaultPayin.status.asPayinMethodStatus }
            return missingConnection == .payin ? .needsSetup : .noNeedToConnect
        }()

        let payinMethods = paymentMethods.payinMethods.map {
            ConnectedPaymentMethod(fragment: $0.fragments.memberPaymentMethodFragment)
        }
        let payoutMethods = paymentMethods.payoutMethods.map {
            ConnectedPaymentMethod(fragment: $0.fragments.memberPaymentMethodFragment)
        }
        let availableMethods: [AvailablePaymentMethod] = paymentMethods.availableMethods.map {
            .init(
                provider: PaymentProvider.from(graphQL: $0.provider),
                supportsPayin: $0.supportsPayin,
                supportsPayout: $0.supportsPayout
            )
        }
        let defaultPayinMethod = paymentMethods.defaultPayinMethod
            .map { ConnectedPaymentMethod(fragment: $0.fragments.memberPaymentMethodFragment) }
        let defaultPayoutMethod = paymentMethods.defaultPayoutMethod
            .map { ConnectedPaymentMethod(fragment: $0.fragments.memberPaymentMethodFragment) }

        let activeTypes = data.currentMember.activeContracts.map(\.currentAgreement.productVariant.typeOfContract)
        let pendingTypes = data.currentMember.pendingContracts.map(\.productVariant.typeOfContract)
        let terminatedTypes = data.currentMember.terminatedContracts
            .map(\.currentAgreement.productVariant.typeOfContract)
        let allContractTypes = (activeTypes + pendingTypes + terminatedTypes)
            .map { TypeOfContract.resolve(for: $0) }

        self.init(
            status: status,
            chargingDay: paymentMethods.chargingDay,
            defaultPayinMethod: defaultPayinMethod,
            payinMethods: payinMethods,
            defaultPayoutMethod: defaultPayoutMethod,
            payoutMethods: payoutMethods,
            availableMethods: availableMethods,
            missingConnection: missingConnection,
            layout: .init(contractTypes: allContractTypes)
        )
    }
}

extension PaymentNoticeData {
    init(data: OctopusGraphQL.PaymentNoticesQuery.Data) {
        self.init(
            memberId: data.currentMember.id,
            preChargeNoticeId: data.currentMember.showPreChargeNotice,
            retryChargeNoticeId: data.currentMember.showRetryChargeNotice
        )
    }
}

extension PaymentCore.MissingPaymentConnection {
    init?(graphQL: GraphQLEnum<OctopusGraphQL.MissingPaymentConnection>?) {
        switch graphQL {
        case .case(.payin): self = .payin
        case .case(.payout): self = .payout
        default: return nil
        }
    }
}

extension PaymentProvider {
    static func from(graphQL provider: GraphQLEnum<OctopusGraphQL.MemberPaymentProvider>) -> PaymentProvider {
        switch provider {
        case .case(.trustly): return .trustly
        case .case(.swish): return .swish
        case .case(.nordea): return .nordea
        case .case(.invoice): return .invoice
        default: return .unknown
        }
    }

    var asMemberPaymentProvider: OctopusGraphQL.MemberPaymentProvider? {
        switch self {
        case .trustly: return .trustly
        case .swish: return .swish
        case .nordea: return .nordea
        case .invoice: return .invoice
        case .unknown: return nil
        }
    }
}

extension ConnectedPaymentMethod {
    /// Charge fragments only carry the provider name, so the method is reconstructed without any details.
    static func from(providerString: String?) -> ConnectedPaymentMethod? {
        guard let providerString else { return nil }
        return .init(
            status: .active,
            isDefault: true,
            method: .init(provider: .from(providerString: providerString))
        )
    }
}

@MainActor
extension ConnectedPaymentMethod {
    init(fragment: OctopusGraphQL.MemberPaymentMethodFragment) {
        let status: PaymentMethodStatus = {
            switch fragment.status {
            case .case(.active): return .active
            case .case(.pending): return .pending
            default: return .unknown
            }
        }()
        let method: PaymentMethod = {
            let bankAccount: PaymentMethod.BankAccount? = {
                guard let bankAccount = fragment.details?.asPaymentMethodBankAccountDetails else { return nil }
                return .init(account: bankAccount.account, bank: bankAccount.bank)
            }()
            switch PaymentProvider.from(graphQL: fragment.provider) {
            case .trustly:
                return .trustly(bankAccount: bankAccount)
            case .nordea:
                return .nordea(bankAccount: bankAccount)
            case .swish:
                return .swish(phoneNumber: fragment.details?.asPaymentMethodSwishDetails?.phoneNumber)
            case .invoice:
                let delivery: PaymentMethod.InvoiceDelivery? = {
                    guard let invoice = fragment.details?.asPaymentMethodInvoiceDetails else { return nil }
                    switch invoice.delivery {
                    case .case(.kivra): return .kivra
                    case .case(.mail): return .email(invoice.email)
                    default: return .unknown
                    }
                }()
                return .invoice(delivery: delivery)
            case .unknown:
                return .unknown
            }
        }()
        self.init(
            status: status,
            isDefault: fragment.isDefault,
            method: method
        )
    }
}

class hPaymentClientOctopus: hPaymentClient {
    @Inject private var octopus: hOctopus

    func getPaymentData() async throws -> (upcoming: PaymentData?, ongoing: [PaymentData]) {
        // Capture client on MainActor to avoid crossing actor boundary with non-Sendable `hOctopus`
        let client = octopus.client

        async let dataResult = client.fetch(query: OctopusGraphQL.PaymentDataQuery())
        async let paymentDetailsResult = client.fetch(query: OctopusGraphQL.PaymentMethodsQuery(version: 2))

        let (data, paymentDetailsData) = try await (dataResult, paymentDetailsResult)

        let amountPerReferral = MonetaryAmount(
            fragment: data.currentMember.referralInformation.monthlyDiscountPerReferral.fragments
                .moneyFragment
        )
        let upcomingPayment = PaymentData(
            with: data,
            paymentMethodsData: paymentDetailsData,
            amountPerReferral: amountPerReferral
        )
        let ongoingPayments: [PaymentData] = data.currentMember.ongoingCharges.compactMap {
            .init(
                with: $0.fragments.memberChargeFragment,
                paymentDataQueryCurrentMember: data.currentMember,
                amountPerReferral: amountPerReferral
            )
        }
        return (upcomingPayment, ongoingPayments)
    }

    func getPaymentStatusData() async throws -> PaymentStatusData {
        let query = OctopusGraphQL.PaymentMethodsQuery(version: 2)
        let data = try await octopus.client.fetch(query: query)
        return PaymentStatusData(data: data)
    }

    func getPaymentNoticeData() async throws -> PaymentNoticeData {
        let query = OctopusGraphQL.PaymentNoticesQuery()
        let data = try await octopus.client.fetch(query: query)
        return PaymentNoticeData(data: data)
    }

    func getPaymentHistoryData() async throws -> [PaymentHistoryListData] {
        let query = OctopusGraphQL.PaymentHistoryDataQuery()
        let data = try await octopus.client.fetch(query: query)
        return PaymentHistoryListData.getHistory(with: data.currentMember)
    }

    func setupPaymentMethod(_ type: PaymentMethodSetupType) async throws -> PaymentSetupResult {
        switch type {
        case .trustly:
            let input = OctopusGraphQL.PaymentMethodSetupTrustlyInput(
                successUrl: Environment.current.webBaseURL.appending(path: "success").absoluteString,
                failureUrl: Environment.current.webBaseURL.appending(path: "fail").absoluteString
            )
            let mutation = OctopusGraphQL.PaymentMethodSetupTrustlyMutation(input: input)
            let data = try await octopus.client.mutation(mutation: mutation)!
            return data.paymentMethodSetupTrustly.fragments.paymentMethodSetupOutputFragment.toPaymentSetupResult()
        case let .nordeaPayout(accountNumber):
            let input = OctopusGraphQL.PaymentMethodSetupNordeaPayoutInput(
                accountNumber: accountNumber
            )
            let mutation = OctopusGraphQL.PaymentMethodSetupNordeaPayoutMutation(input: input)
            let data = try await octopus.client.mutation(mutation: mutation)!
            return data.paymentMethodSetupNordeaPayout.fragments.paymentMethodSetupOutputFragment.toPaymentSetupResult()
        case let .swishPayout(phoneNumber):
            let input = OctopusGraphQL.PaymentMethodSetupSwishInput(
                phoneNumber: phoneNumber
            )
            let mutation = OctopusGraphQL.PaymentMethodSetupSwishPayoutMutation(input: input)
            let data = try await octopus.client.mutation(mutation: mutation)!
            return data.paymentMethodSetupSwishPayout.fragments.paymentMethodSetupOutputFragment.toPaymentSetupResult()
        case .swishPayin:
            let mutation = OctopusGraphQL.PaymentMethodSetupSwishPayinMutation()
            let data = try await octopus.client.mutation(mutation: mutation)!
            return data.paymentMethodSetupSwishPayin.fragments.paymentMethodSetupOutputFragment
                .toPaymentSetupResult()
        }
    }

    func getPaymentSetupStatus(orderId: String) async throws -> PaymentSetupResult.PaymentSetupStatus {
        let query = OctopusGraphQL.PaymentMethodSetupStatusQuery(orderId: orderId)
        guard let result = try await octopus.client.fetch(query: query).paymentMethodSetupStatus else {
            return .unknown
        }
        switch result.status {
        case .case(.active): return .active
        case .case(.pending): return .pending
        case .case(.failed):
            if let message = result.error?.message {
                throw PaymentError.missingDataError(message: message)
            }
            return .failed
        default: return .unknown
        }
    }

    func setDefaultPaymentMethod(_ method: PaymentMethod) async throws {
        guard let provider = method.provider.asMemberPaymentProvider else {
            throw PaymentError.missingDataError(message: L10n.General.errorBody)
        }
        let mutation = OctopusGraphQL.PaymentMethodSetDefaultPayinMutation(provider: .case(provider))
        let data = try await octopus.client.mutation(mutation: mutation)
        if let userError = data?.paymentMethodSetDefaultPayin {
            throw PaymentError.missingDataError(message: userError.message)
        }
    }

    func setDefaultPayoutMethod(_ method: PaymentMethod) async throws {
        guard let provider = method.provider.asMemberPaymentProvider else {
            throw PaymentError.missingDataError(message: L10n.General.errorBody)
        }
        let mutation = OctopusGraphQL.PaymentMethodSetDefaultPayoutMutation(provider: .case(provider))
        let data = try await octopus.client.mutation(mutation: mutation)
        if let userError = data?.paymentMethodSetDefaultPayout {
            throw PaymentError.missingDataError(message: userError.message)
        }
    }

    func removePaymentMethod(_ provider: PaymentProvider) async throws {
        guard let provider = provider.asMemberPaymentProvider else {
            throw PaymentError.missingDataError(message: L10n.General.errorBody)
        }
        let mutation = OctopusGraphQL.PaymentMethodRemoveMethodMutation(provider: .case(provider))
        let data = try await octopus.client.mutation(mutation: mutation)
        if let userError = data?.paymentMethodRemoveMethod {
            throw PaymentError.missingDataError(message: userError.message)
        }
    }

    func chargeOutstandingPayment() async throws {
        let mutation = OctopusGraphQL.ManuallyChargeMemberMutation()
        let data = try await octopus.client.mutation(mutation: mutation)
        if let userError = data?.manuallyChargeMember.userError {
            throw PaymentError.missingDataError(message: userError.message)
        }
    }

    func getMissedPaymentData() async throws -> PaymentCore.MissedPaymentData? {
        let query = OctopusGraphQL.MisssedChargeIdQuery()
        let data = try await octopus.client.fetch(query: query)
        guard let id = data.currentMember.missedChargeIdToChargeManually else { return nil }

        let (statusData, historyData) = try await (getPaymentStatusData(), getPaymentHistoryData())
        let paymentMethodData = statusData.defaultOrFirstDefaultPayinMethod
        let paymentData =
            historyData
            .flatMap({ $0.valuesPerMonth })
            .compactMap({ $0.paymentData })
            .first(where: { $0.id == id })

        guard let paymentMethodData, var paymentData else { return nil }
        paymentData.showStatusInfo = false

        return .init(
            paymentData: paymentData,
            paymentMethodData: paymentMethodData
        )
    }
}

extension OctopusGraphQL.PaymentMethodSetupOutputFragment {
    func toPaymentSetupResult() -> PaymentSetupResult {
        let status: PaymentSetupResult.PaymentSetupStatus = {
            switch self.status {
            case .case(.active): return .active
            case .case(.pending): return .pending
            case .case(.failed): return .failed
            default: return .unknown
            }
        }()
        return PaymentSetupResult(status: status, orderId: orderId, url: url, errorMessage: error?.message)
    }
}

@MainActor
extension PaymentData {
    // used for upcoming payment
    init?(
        with data: OctopusGraphQL.PaymentDataQuery.Data,
        paymentMethodsData: OctopusGraphQL.PaymentMethodsQuery.Data,
        amountPerReferral: MonetaryAmount
    ) {
        guard let futureCharge = data.currentMember.futureCharge else { return nil }
        let chargeFragment = futureCharge.fragments.memberChargeFragment
        let referralDiscount: Discount? = {
            if let referalDiscount = chargeFragment.referralDiscount?.fragments.moneyFragment {
                let referralDescription = data.currentMember.referralInformation.fragments
                    .memberReferralInformationCodeFragment
                    .asReedeemedCampaing()
                return Discount.init(
                    with: referalDiscount,
                    discountDto: referralDescription
                )
            }
            return nil
        }()

        let payinMethod: ConnectedPaymentMethod? = paymentMethodsData.currentMember.paymentMethods.defaultPayinMethod
            .map { ConnectedPaymentMethod(fragment: $0.fragments.memberPaymentMethodFragment) }

        self.init(
            id: data.currentMember.futureCharge?.id ?? "",
            payment: .init(with: chargeFragment),
            status: PaymentData.PaymentStatus.getStatus(for: chargeFragment, with: data.currentMember),
            contracts: chargeFragment.chargeBreakdown.compactMap {
                .init(with: $0)
            },
            referralDiscount: referralDiscount,
            amountPerReferral: amountPerReferral,
            payinMethod: payinMethod,
            addedToThePayment: []
        )
    }

    // used for ongoing payments
    init(
        with data: OctopusGraphQL.MemberChargeFragment,
        paymentDataQueryCurrentMember: OctopusGraphQL.PaymentDataQuery.Data.CurrentMember,
        amountPerReferral: MonetaryAmount
    ) {
        let referralDiscount: Discount? = {
            if let referalDiscount = data.referralDiscount?.fragments.moneyFragment {
                let referralDescription = paymentDataQueryCurrentMember.referralInformation.fragments
                    .memberReferralInformationCodeFragment
                    .asReedeemedCampaing()
                return Discount(with: referalDiscount, discountDto: referralDescription)
            }
            return nil
        }()
        let payingMethod = ConnectedPaymentMethod.from(providerString: data.paymentProvider)
        self.init(
            id: data.id ?? "",
            payment: .init(with: data),
            status: PaymentData.PaymentStatus.getStatus(for: data, with: paymentDataQueryCurrentMember),
            contracts: data.chargeBreakdown.compactMap {
                .init(with: $0)
            },
            referralDiscount: referralDiscount,
            amountPerReferral: amountPerReferral,
            payinMethod: payingMethod,
            addedToThePayment: []
        )
    }
}

@MainActor
extension PaymentData.PaymentStatus {
    static func getStatus(
        for charge: OctopusGraphQL.MemberChargeFragment,
        with data: OctopusGraphQL.PaymentDataQuery.Data.CurrentMember
    ) -> PaymentData.PaymentStatus {
        switch charge.status {
        case let .case(t):
            switch t {
            case .failed:
                return .upcoming
            case .pending:
                return .pending
            case .success:
                return .success
            case .upcoming:
                let previousChargesPeriods =
                    data.futureCharge?.chargeBreakdown.flatMap(\.periods)
                    .filter(\.isPreviouslyFailedCharge) ?? []
                let from = previousChargesPeriods.compactMap(\.fromDate.localDateToDate).min()
                let to = previousChargesPeriods.compactMap(\.toDate.localDateToDate).max()
                if let from, let to {
                    return .failedForPrevious(from: from.localDateString, to: to.localDateString)
                }
                return .upcoming
            }
        case .unknown:
            return .unknown
        }
    }
}

@MainActor
extension PaymentData.PaymentStack {
    init(with data: OctopusGraphQL.MemberChargeFragment) {
        self.init(
            gross: .init(fragment: data.gross.fragments.moneyFragment),
            net: .init(fragment: data.net.fragments.moneyFragment),
            carriedAdjustment: .init(optionalFragment: data.carriedAdjustment?.fragments.moneyFragment),
            settlementAdjustment: .init(optionalFragment: data.settlementAdjustment?.fragments.moneyFragment),
            date: data.date
        )
    }
}

@MainActor
extension PaymentData.ContractPaymentDetails {
    init(
        with data: OctopusGraphQL.MemberChargeFragment.ChargeBreakdown
    ) {
        self.init(
            id: UUID().uuidString,
            title: data.displayTitle,
            subtitle: data.displaySubtitle,
            netAmount: .init(fragment: data.net.fragments.moneyFragment),
            grossAmount: .init(fragment: data.gross.fragments.moneyFragment),
            periods: data.periods.compactMap { .init(with: $0) },
            priceBreakdown:
                data.insurancePriceBreakdown.map {
                    .init(
                        displayTitle: $0.displayTitle,
                        amount: MonetaryAmount(fragment: $0.amount.fragments.moneyFragment)
                    )
                }
        )
    }
}

@MainActor
extension PaymentData.PeriodInfo {
    init(with data: OctopusGraphQL.MemberChargeFragment.ChargeBreakdown.Period) {
        let isOutstanding = data.isPreviouslyFailedCharge
        self.init(
            id: UUID().uuidString,
            from: data.fromDate,
            to: data.toDate,
            amount: .init(fragment: data.amount.fragments.moneyFragment),
            isOutstanding: isOutstanding,
            desciption: {
                if isOutstanding {
                    return L10n.paymentsOutstandingPayment
                } else {
                    return data.getDescription
                }
            }()
        )
    }
}

@MainActor
extension OctopusGraphQL.MemberChargeFragment.ChargeBreakdown.Period {
    fileprivate var getDescription: String? {
        guard let fromDate = fromDate.localDateToDate,
            let toDate = toDate.localDateToDate
        else {
            return nil
        }
        if fromDate.isFirstDayOfMonth, toDate.isLastDayOfMonth {
            return L10n.paymentsPeriodFull
        } else {
            let days = toDate.daysBetween(start: fromDate) + 1
            return L10n.paymentsPeriodDays(String(days))
        }
    }
}

@MainActor
extension PaymentHistoryListData {
    static func getHistory(
        with data: OctopusGraphQL.PaymentHistoryDataQuery.Data.CurrentMember
    ) -> [PaymentHistoryListData] {
        var paymentHistoryList: [PaymentHistoryListData] = []
        var payments = [PaymentData]()
        var nextPayment: PaymentData?
        for item in data.pastCharges.enumerated() {
            if item.offset == 0 {
                let store: PaymentStore = globalAppStateContainer.get()
                nextPayment = store.ongoingPaymentData.first ?? store.paymentData
            }
            let paymentData = PaymentData(
                with: item.element.fragments.memberChargeFragment,
                referralInfo: data.referralInformation,
                nextPayment: nextPayment
            )
            nextPayment = paymentData
            payments.append(paymentData)
        }
        let charges = payments.compactMap { PaymentHistory(id: $0.id, paymentData: $0) }
        let groupedPaymenthsByYear = Dictionary(grouping: charges, by: { $0.paymentData.payment.date.year ?? 0 })

        for year in groupedPaymenthsByYear.keys.sorted(by: { $0 > $1 }) {
            let history = groupedPaymenthsByYear[year] ?? []
            let paymentHistoryForYear = PaymentHistoryListData(
                id: String(year),
                year: year,
                valuesPerMonth: history
            )
            paymentHistoryList.append(paymentHistoryForYear)
        }
        return paymentHistoryList
    }
}

@MainActor
extension PaymentData {
    init(
        with data: OctopusGraphQL.MemberChargeFragment,
        referralInfo: OctopusGraphQL.PaymentHistoryDataQuery.Data.CurrentMember.ReferralInformation,
        nextPayment: PaymentData? = nil
    ) {
        let amountPerReferral = MonetaryAmount(
            fragment: referralInfo.monthlyDiscountPerReferral.fragments.moneyFragment
        )
        let chargeFragment = data
        let referralDiscount: Discount? = {
            if let referalDiscount = chargeFragment.referralDiscount?.fragments.moneyFragment {
                let referralDescription = referralInfo.fragments.memberReferralInformationCodeFragment
                    .asReedeemedCampaing()
                return Discount(with: referalDiscount, discountDto: referralDescription)
            }
            return nil
        }()

        let payingMethod = ConnectedPaymentMethod.from(providerString: data.paymentProvider)
        self.init(
            id: data.id ?? "",
            payment: .init(with: chargeFragment),
            status: PaymentData.PaymentStatus.getStatus(with: chargeFragment, and: nextPayment),
            contracts: chargeFragment.chargeBreakdown.compactMap {
                .init(with: $0)
            },
            referralDiscount: referralDiscount,
            amountPerReferral: amountPerReferral,
            payinMethod: payingMethod,
            addedToThePayment: {
                if let nextPayment {
                    [nextPayment]
                } else {
                    []
                }
            }()
        )
    }
}

extension PaymentData.PaymentStatus {
    static func getStatus(
        with data: OctopusGraphQL.MemberChargeFragment,
        and nextPayment: PaymentData?
    ) -> PaymentData.PaymentStatus {
        switch data.status {
        case let .case(status):
            switch status {
            case .failed:
                return .addedtoFuture(
                    date: nextPayment?.payment.date ?? ""
                )
            case .pending:
                return .pending
            case .success:
                return .success
            case .upcoming:
                return .upcoming
            }
        case .unknown:
            return .unknown
        }
    }
}
