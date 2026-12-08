import AutomaticLog
import Foundation
import hCore

@MainActor
public class ProfileService {
    @Inject var client: ProfileClient

    public init() {}

    @Log
    public func getProfileState() async throws -> (
        memberData: MemberDetails, partnerData: PartnerData?, canCreateInsuranceEvidence: Bool,
        hasTravelInsurances: Bool
    ) {
        try await client.getProfileState()
    }

    @Log
    public func getMemberDetails() async throws -> MemberDetails {
        try await client.getMemberDetails()
    }

    @Log
    public func postDeleteRequest() async throws {
        try await client.postDeleteRequest()
    }

    @Log
    public func updateLanguage() async throws {
        try await client.updateLanguage()
    }

    // The result tuple echoes the same contact details back and cannot be annotated,
    // so the output is not logged.
    @Log(.error, masked: ["email", "phone"])
    public func update(email: String?, phone: String?) async throws -> (email: String, phone: String) {
        try await client.update(email: email ?? "", phone: phone ?? "")
    }

    @Log(.error, masked: ["email"])
    public func update(email: String) async throws -> String {
        try await client.update(email: email)
    }

    @Log(masked: ["eurobonus"])
    public func update(eurobonus: String) async throws -> PartnerData {
        try await client.update(eurobonus: eurobonus)
    }

    @Log
    public func updateSubscriptionPreference(to subscribed: Bool) async throws {
        try await client.updateSubscriptionPreference(to: subscribed)
    }
}
