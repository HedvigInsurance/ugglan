import AppStateContainer
import AutomaticLog
import Foundation
import Observation
import UserNotifications
import hCore

@MainActor
@PersistableStore
@Observable
public final class ProfileStore: AppStore {
    @ObservationIgnored @Inject private var profileService: ProfileClient

    public private(set) var partnerData: PartnerData?
    public private(set) var memberDetails: MemberDetails?
    public private(set) var pushNotificationStatus: Int?
    public private(set) var pushNotificationsSnoozeDate: Date?
    public private(set) var hasTravelCertificates: Bool = false
    public private(set) var canCreateInsuranceEvidence: Bool = false
    public private(set) var canCreateTravelInsurance: Bool = false

    @Transient public private(set) var fetchProfileStateError: String?
    @Transient public private(set) var fetchMemberDetailsError: String?
    @Transient public private(set) var updateLanguageError: String?

    public init() {
        // UNUserNotificationCenter asserts outside an app bundle (e.g. hostless unit-test bundles)
        guard Bundle.main.bundleURL.pathExtension == "app" else { return }
        Task { [weak self] in
            let settings = await UNUserNotificationCenter.current().notificationSettings()
            self?.pushNotificationStatus = settings.authorizationStatus.rawValue
        }
    }

    public var showTravelCertificate: Bool {
        hasTravelCertificates || canCreateTravelInsurance
    }

    public func pushNotificationCurrentStatus() -> UNAuthorizationStatus {
        if let status = pushNotificationStatus, let status = UNAuthorizationStatus(rawValue: status) {
            return status
        }
        return .notDetermined
    }

    public var shouldShowNotificationCard: Bool {
        let requiredTimeForSnooze: Double = TimeInterval.days(numberOfDays: 30)
        return pushNotificationCurrentStatus() != .authorized
            && (pushNotificationsSnoozeDate ?? Date().addingTimeInterval(-(requiredTimeForSnooze + 1)))
                .distance(to: Date()) > requiredTimeForSnooze
    }

    public func fetchProfileState() async {
        do {
            let (member, partner, canCreateInsuranceEvidence, hasTravelInsurances) =
                try await profileService.getProfileState()
            partnerData = partner
            self.canCreateInsuranceEvidence = canCreateInsuranceEvidence
            memberDetails = member
            canCreateTravelInsurance = member.isTravelCertificateEnabled
            hasTravelCertificates = hasTravelInsurances
            fetchProfileStateError = nil
        } catch {
            fetchProfileStateError = error.localizedDescription
        }
    }

    public func fetchMemberDetails() async {
        do {
            memberDetails = try await profileService.getMemberDetails()
            fetchMemberDetailsError = nil
        } catch {
            fetchMemberDetailsError = error.localizedDescription
        }
    }

    public func updateLanguage() async {
        do {
            try await profileService.updateLanguage()
            updateLanguageError = nil
        } catch {
            updateLanguageError = error.localizedDescription
        }
    }

    public func setMember(memberData: MemberDetails) {
        memberDetails = memberData
    }

    public func setMemberDetails(_ details: MemberDetails) {
        memberDetails = details
    }

    public func setMemberEmail(_ email: String) {
        memberDetails?.email = email
    }

    public func setMemberPhone(_ phone: String) {
        memberDetails?.phone = phone
    }

    public func setEurobonusNumber(partnerData: PartnerData?) {
        self.partnerData = partnerData
    }

    public func setPushNotificationStatus(_ status: Int?) {
        pushNotificationStatus = status
    }

    public func setPushNotificationsTo(date: Date?) {
        pushNotificationsSnoozeDate = date
    }
}

public struct PartnerData: Codable, Equatable, Hashable, Sendable {
    public let sas: PartnerDataSas?

    public var shouldShowEuroBonus: Bool {
        sas?.eligible ?? false
    }

    public var isConnected: Bool {
        !(sas?.eurobonusNumber ?? "").isEmpty
    }

    public init(sas: PartnerDataSas?) {
        self.sas = sas
    }
}

@Loggable
public struct PartnerDataSas: Codable, Equatable, Hashable, Sendable {
    public let eligible: Bool
    @Masked public let eurobonusNumber: String?
    public init(eligible: Bool, eurobonusNumber: String?) {
        self.eligible = eligible
        self.eurobonusNumber = eurobonusNumber
    }
}
