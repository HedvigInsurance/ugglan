import AddonsCore

@MainActor
public protocol CrossSellClient: Sendable {
    func getCrossSell(source: CrossSellSource) async throws -> CrossSells
    func getAddonBanners(source: AddonSource) async throws -> [AddonBanner]
}

public enum CrossSellSource: Codable, Hashable, Sendable {
    public typealias RawValue = String

    case homeXSell
    case closedClaim(claimId: String, contractId: String?)
    case changeTier(contractId: String)
    case changeMileage(contractId: String)
    case addon
    case movingFlow(contractId: String)
    case home
    case insurances
    case onboarding
    case inChat

    public var rawValue: RawValue {
        switch self {
        case .homeXSell: "homeXSell"
        case .closedClaim: "closedClaim"
        case .changeTier: "changeTier"
        case .changeMileage: "changeMileage"
        case .addon: "addon"
        case .movingFlow: "movingFlow"
        case .home: "home"
        case .insurances: "insurances"
        case .onboarding: "onboarding"
        case .inChat: "inChat"
        }
    }
}
