import ClaimsCore
import hCore
import hCoreUI

// `TrackingViewNameProtocol` and `PillColor` live in hCoreUI, which ClaimsCore doesn't link, so the model's
// tracking name and pill colour are attached here.

extension ClaimModel: @retroactive TrackingViewNameProtocol {
    public var nameForTracking: String {
        .init(describing: ClaimDetailView.self)
    }
}

extension ClaimModel.ClaimStatus {
    var pillColor: PillColor {
        switch self {
        case .closed: .grey
        case .reopened: .amber
        default: .grey
        }
    }
}
