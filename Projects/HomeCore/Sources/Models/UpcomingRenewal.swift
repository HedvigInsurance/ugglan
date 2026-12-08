import Foundation

public struct UpcomingRenewal: Codable, Equatable, Sendable {
    public let renewalDate: String?
    public let draftCertificateUrl: String?

    public init(
        renewalDate: String?,
        draftCertificateUrl: String?
    ) {
        self.renewalDate = renewalDate
        self.draftCertificateUrl = draftCertificateUrl
    }
}
