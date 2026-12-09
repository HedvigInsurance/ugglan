import Combine
import Foundation

@testable import hCore

final class MockFeatureFlagsClient: FeatureFlagsClient, @unchecked Sendable {
    private let subject = PassthroughSubject<FeatureData, Never>()

    var featureData: AnyPublisher<FeatureData, Never> {
        subject.eraseToAnyPublisher()
    }

    func setup(with _: [String: String]) async throws {
        // Tests push feature data through `send(_:)`, so there's nothing to set up
    }

    func updateContext(context _: [String: String]) {
        // Tests push feature data through `send(_:)`, so the context is unused
    }

    func send(_ data: FeatureData) {
        subject.send(data)
    }
}

extension FeatureData {
    static func allOff(showYearInReview: Bool = false) -> FeatureData {
        FeatureData(
            isUpdateNecessary: false,
            osVersionTooLow: false,
            emailPreferencesEnabled: false,
            isDemoMode: true,
            isNewConversationFromInboxEnabled: false,
            isPuppyGuideEnabled: false,
            isResumeClaimEnabled: false,
            isOnboardingEnabled: false,
            isTerminationRedirectionEnabled: false,
            isAnalyticsEnabled: false,
            isResumingOngoingShopSessionsEnabled: false,
            isCancelInsuranceHiddenFromHomeScreen: false,
            isChangeMileageEnabled: false,
            showYearInReview: showYearInReview,
        )
    }
}
