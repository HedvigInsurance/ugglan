import Foundation

public struct ChangeAddonInput: Identifiable, Equatable, Sendable {
    public let id: String = UUID().uuidString

    public let contractInfos: [AddonContractInfo]?
    public let addonSource: AddonSource
    public let preselectedAddonTitle: String?
    /// Overrides the `user_flow` a purchase is reported with. `addonSource` still decides which offers are fetched.
    public let analyticsOrigin: AddonAnalyticsOrigin?
    public init(
        addonSource: AddonSource,
        contractInfos: [AddonContractInfo]? = nil,
        preselectedAddonTitle: String? = nil,
        analyticsOrigin: AddonAnalyticsOrigin? = nil
    ) {
        self.addonSource = addonSource
        self.contractInfos = contractInfos
        self.preselectedAddonTitle = preselectedAddonTitle
        self.analyticsOrigin = analyticsOrigin
    }
}

public enum AddonAnalyticsOrigin: String, Codable, Sendable {
    /// The sheet shown after a finished flow (coverage level change, move, add-on purchase, closed claim).
    case smartCrossSell = "smart_x_sell"
    /// The sheet opened from the home screen.
    case homeCrossSell = "home"
}

public enum AddonSource: String, Codable, Sendable {
    case insurances = "INSURANCES_TAB"
    case contractDetail = "CONTRACT_DETAIL"
    case homeScreen = "HOME_SCREEN"
    case homeCrossSellSheet = "HOME_CROSS_SELL_SHEET"
    case travelCertificates = "TRAVEL_CERTIFICATES"
    case deeplink = "DEEPLINK"
}
