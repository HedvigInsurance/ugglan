import Foundation

public struct HomeContract: Codable, Equatable, Identifiable, Sendable {
    public var id: String?
    public var upcomingRenewal: UpcomingRenewal?
    public var displayName: String

    public init(
        upcomingRenewal: UpcomingRenewal?,
        displayName: String
    ) {
        self.upcomingRenewal = upcomingRenewal
        self.displayName = displayName
    }
}
