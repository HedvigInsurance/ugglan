import AutomaticLog
import Foundation

@Loggable
public struct MemberDetails: Codable, Equatable, Identifiable, Hashable, Sendable {
    public var id: String
    @Masked public var phone: String?
    @Masked public var email: String?
    public var firstName: String
    public var lastName: String
    public let isTravelCertificateEnabled: Bool
    public let isContactInfoUpdateNeeded: Bool

    public var displayName: String {
        firstName + " " + lastName
    }

    public init(
        id: String,
        firstName: String,
        lastName: String,
        phone: String?,
        email: String?,
        hasTravelCertificate: Bool,
        isContactInfoUpdateNeeded: Bool
    ) {
        self.id = id
        self.firstName = firstName
        self.lastName = lastName
        self.phone = phone
        self.email = email
        isTravelCertificateEnabled = hasTravelCertificate
        self.isContactInfoUpdateNeeded = isContactInfoUpdateNeeded
    }
}
