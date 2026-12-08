import HomeCore
import hCoreUI

// `TrackingViewNameProtocol` lives in hCoreUI, which HomeCore doesn't link, so the FAQ models pick up their
// tracking names here.

extension FAQModel: @retroactive TrackingViewNameProtocol {
    public var nameForTracking: String {
        .init(describing: HelpCenterQuestionView.self)
    }
}

extension FaqTopic: @retroactive TrackingViewNameProtocol {
    public var nameForTracking: String {
        .init(describing: HelpCenterTopicView.self)
    }
}
