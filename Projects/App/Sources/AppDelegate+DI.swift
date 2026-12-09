import AddonsCore
import Apollo
import AppStateContainer
import AuthenticationCore
import CampaignCore
import ChangeMileageCore
import ChangeTierCore
import ChatCore
import ClaimsCore
import ContractsCore
import CrossSellCore
import EditStakeholdersCore
import Environment
import Forever
import Foundation
@preconcurrency import HedvigShared
import HomeCore
import InsuranceEvidence
import MoveFlowCore
import Onboarding
import PaymentCore
import ProfileCore
import SubmitClaimChat
import TerminateContractsCore
import TravelCertificateCore
import YearInReviewCore
import hCore
import hGraphQL

@MainActor
enum DI {
    /// Runs before any view is built. The logged-out view model resolves the important messages client when it is
    /// created, so registering the client any later crashes at launch.
    static func initServices() {
        Dependencies.shared.add(module: Module { () -> URLOpener in DefaultURLOpener() })
        let publicImportantMessagesClient = PublicImportantMessagesClientOctopus()
        Dependencies.shared.add(module: Module { () -> PublicImportantMessagesClient in publicImportantMessagesClient })
    }

    static func initAndRegisterClient() {
        let authorizationService = AuthenticationClientAuthLib()
        Dependencies.shared.add(module: Module { () -> AuthenticationClient in authorizationService })
        let ugglanStore: UgglanStore = globalAppStateContainer.get()
        let dateService = DateService(locale: Localization.Locale.currentLocale.value)
        Dependencies.shared.add(module: Module { () -> DateService in dateService })
        if ugglanStore.isDemoMode {
            let featureFlagsClient = FeatureFlagsDemo()
            let hPaymentService = hPaymentClientDemo()
            let fetchClaimsService = FetchClaimsClientDemo()
            let hClaimFileUploadService = hClaimFileUploadClientDemo()
            let fetchContractsService = FetchContractsClientDemo()
            let foreverService = ForeverClientDemo()
            let profileDemoService = ProfileClientDemo()
            let homeServiceDemo = HomeClientDemo()
            let analyticsService = AnalyticsClientDemo()
            let eventTrackingClient = EventTrackingClientDemo()
            let notificationClient = NotificationClientDemo()
            let conversationsClient = ConversationsDemoClient()
            let changeTierClient = ChangeTierClientDemo()
            let changeMileageClient = ChangeMileageClientDemo()
            let addonClient = AddonsClientDemo()
            let fetchClaimDetailsDemoClient = FetchClaimDetailsClientDemo()
            let crossSellClient = CrossSellClientDemo()
            let campaignClient = hCampaignClientDemo()
            let insuranceEvidenceClient = InsuranceEvidenceClientDemo()
            let petChipIdClient = PetChipIdClientDemo()
            let onboardingClient = OnboardingClientDemo()
            let puppyGuideClient = PuppyGuideClientDemo()
            let terminateContractsClient = TerminateContractsClientDemo()
            let yearInReviewClient = YearInReviewClientDemo()

            Dependencies.shared.add(module: Module { () -> FeatureFlagsClient in featureFlagsClient })
            Dependencies.shared.add(module: Module { () -> ExperimentProvider in featureFlagsClient })
            Dependencies.shared.add(module: Module { () -> hPaymentClient in hPaymentService })
            Dependencies.shared.add(module: Module { () -> hFetchClaimsClient in fetchClaimsService })
            Dependencies.shared.add(module: Module { () -> hClaimFileUploadClient in hClaimFileUploadService })
            Dependencies.shared.add(module: Module { () -> FetchContractsClient in fetchContractsService })
            Dependencies.shared.add(module: Module { () -> ForeverClient in foreverService })
            Dependencies.shared.add(module: Module { () -> ProfileClient in profileDemoService })
            Dependencies.shared.add(module: Module { () -> HomeClient in homeServiceDemo })
            Dependencies.shared.add(module: Module { () -> AnalyticsClient in analyticsService })
            Dependencies.shared.add(module: Module { () -> EventTrackingClient in eventTrackingClient })
            Dependencies.shared.add(module: Module { () -> NotificationClient in notificationClient })
            Dependencies.shared.add(module: Module { () -> ConversationsClient in conversationsClient })
            Dependencies.shared.add(module: Module { () -> ConversationClient in conversationsClient })
            Dependencies.shared.add(module: Module { () -> ChangeTierClient in changeTierClient })
            Dependencies.shared.add(module: Module { () -> ChangeMileageClient in changeMileageClient })
            Dependencies.shared.add(module: Module { () -> AddonsClient in addonClient })
            Dependencies.shared.add(module: Module { () -> hFetchClaimDetailsClient in fetchClaimDetailsDemoClient })
            Dependencies.shared.add(module: Module { () -> CrossSellClient in crossSellClient })
            Dependencies.shared.add(module: Module { () -> hCampaignClient in campaignClient })
            Dependencies.shared.add(module: Module { () -> InsuranceEvidenceClient in insuranceEvidenceClient })
            Dependencies.shared.add(module: Module { () -> PetChipIdClient in petChipIdClient })
            Dependencies.shared.add(module: Module { () -> OnboardingClient in onboardingClient })
            Dependencies.shared.add(module: Module { () -> PuppyGuideClient in puppyGuideClient })
            Dependencies.shared.add(module: Module { () -> TerminateContractsClient in terminateContractsClient })
            Dependencies.shared.add(module: Module { () -> YearInReviewClient in yearInReviewClient })
        } else {
            let paymentService = hPaymentClientOctopus()
            let hCampaignsService = hCampaignsClientOctopus()
            let networkClientUrlSession = URLSession(
                configuration: .default,
                delegate: urlSessionTaskDeleage(),
                delegateQueue: nil
            )
            let networkClient = NetworkClient(sessionClient: networkClientUrlSession)
            let moveFlowService = MoveFlowClientOctopus()
            let foreverService = ForeverClientOctopus()
            let profileService = ProfileClientOctopus()
            let editStakeholdersService = EditStakeholdersClientOctopus()
            let homeService = HomeClientOctopus()
            let terminateContractsService = TerminateContractsClientOctopus()
            let fetchContractsService = FetchContractsClientOctopus()
            let hFetchClaimsService = FetchClaimsClientOctopus()
            let travelInsuranceService = TravelInsuranceClientOctopus()
            let featureFlagsClientUnleash = UnleashFeatureFlagsClient(environment: Environment.current)
            let analyticsService = AnalyticsClientOctopus()
            let eventTrackingClient = EventTrackingClientFirebase()
            let notificationService = NotificationClientOctopus()
            let conversationClient = ConversationClientOctopus()
            let conversationsClient = ConversationsClientOctopus()
            let changeTierClient = ChangeTierClientOctopus()
            let changeMileageClient = ChangeMileageClientOctopus()
            let addonClient = AddonsClientOctopus()
            let fetchClaimDetailsClient = FetchClaimDetailsClientOctopus()
            let crossSellClient = CrossSellClientOctopus()
            let insuranceEvidenceClient = InsuranceEvidenceClientOctopus()
            let claimIntentClient = ClaimIntentClientOctopus()
            let petChipIdClient = PetChipIdClientOctopus()
            let onboardingClient = OnboardingClientOctopus()
            let puppyGuideClient = PuppyGuideClientOctopus()
            Dependencies.shared.add(module: Module { () -> ChangeMileageClient in changeMileageClient })
            let yearInReviewClient = YearInReviewClientOctopus()
            switch Environment.current {
            case .staging:
                Dependencies.shared.add(module: Module { () -> FeatureFlagsClient in featureFlagsClientUnleash })
                Dependencies.shared.add(module: Module { () -> ExperimentProvider in featureFlagsClientUnleash })
                Dependencies.shared.add(module: Module { () -> TravelInsuranceClient in travelInsuranceService })
                Dependencies.shared.add(module: Module { () -> ChatFileUploaderClient in networkClient })
                Dependencies.shared.add(module: Module { () -> hPaymentClient in paymentService })
                Dependencies.shared.add(module: Module { () -> hCampaignClient in hCampaignsService })
                Dependencies.shared.add(module: Module { () -> hFetchClaimsClient in hFetchClaimsService })
                Dependencies.shared.add(module: Module { () -> hClaimFileUploadClient in networkClient })
                Dependencies.shared.add(module: Module { () -> FetchContractsClient in fetchContractsService })
                Dependencies.shared.add(module: Module { () -> MoveFlowClient in moveFlowService })
                Dependencies.shared.add(module: Module { () -> ForeverClient in foreverService })
                Dependencies.shared.add(module: Module { () -> ProfileClient in profileService })
                Dependencies.shared.add(module: Module { () -> EditStakeholdersClient in editStakeholdersService })
                Dependencies.shared.add(module: Module { () -> HomeClient in homeService })
                Dependencies.shared.add(module: Module { () -> TerminateContractsClient in terminateContractsService })
                Dependencies.shared.add(module: Module { () -> AnalyticsClient in analyticsService })
                Dependencies.shared.add(module: Module { () -> EventTrackingClient in eventTrackingClient })
                Dependencies.shared.add(module: Module { () -> NotificationClient in notificationService })
                Dependencies.shared.add(module: Module { () -> ConversationClient in conversationClient })
                Dependencies.shared.add(module: Module { () -> ConversationsClient in conversationsClient })
                Dependencies.shared.add(module: Module { () -> ChangeTierClient in changeTierClient })
                Dependencies.shared.add(module: Module { () -> AddonsClient in addonClient })
                Dependencies.shared.add(module: Module { () -> hFetchClaimDetailsClient in fetchClaimDetailsClient })
                Dependencies.shared.add(module: Module { () -> CrossSellClient in crossSellClient })
                Dependencies.shared.add(module: Module { () -> InsuranceEvidenceClient in insuranceEvidenceClient })
                Dependencies.shared.add(module: Module { () -> ClaimIntentClient in claimIntentClient })
                Dependencies.shared.add(module: Module { () -> hSubmitClaimFileUploadClient in networkClient })
                Dependencies.shared.add(module: Module { () -> AuthorizationCodeClient in networkClient })
                Dependencies.shared.add(module: Module { () -> PetChipIdClient in petChipIdClient })
                Dependencies.shared.add(module: Module { () -> OnboardingClient in onboardingClient })
                Dependencies.shared.add(module: Module { () -> PuppyGuideClient in puppyGuideClient })
                Dependencies.shared.add(module: Module { () -> YearInReviewClient in yearInReviewClient })
            case .production, .custom:
                Dependencies.shared.add(module: Module { () -> FeatureFlagsClient in featureFlagsClientUnleash })
                Dependencies.shared.add(module: Module { () -> ExperimentProvider in featureFlagsClientUnleash })
                Dependencies.shared.add(module: Module { () -> TravelInsuranceClient in travelInsuranceService })
                Dependencies.shared.add(module: Module { () -> ChatFileUploaderClient in networkClient })
                Dependencies.shared.add(module: Module { () -> hPaymentClient in paymentService })
                Dependencies.shared.add(module: Module { () -> hCampaignClient in hCampaignsService })
                Dependencies.shared.add(module: Module { () -> hFetchClaimsClient in hFetchClaimsService })
                Dependencies.shared.add(module: Module { () -> hClaimFileUploadClient in networkClient })
                Dependencies.shared.add(module: Module { () -> FetchContractsClient in fetchContractsService })
                Dependencies.shared.add(module: Module { () -> MoveFlowClient in moveFlowService })
                Dependencies.shared.add(module: Module { () -> ForeverClient in foreverService })
                Dependencies.shared.add(module: Module { () -> ProfileClient in profileService })
                Dependencies.shared.add(module: Module { () -> EditStakeholdersClient in editStakeholdersService })
                Dependencies.shared.add(module: Module { () -> HomeClient in homeService })
                Dependencies.shared.add(module: Module { () -> TerminateContractsClient in terminateContractsService })
                Dependencies.shared.add(module: Module { () -> AnalyticsClient in analyticsService })
                Dependencies.shared.add(module: Module { () -> EventTrackingClient in eventTrackingClient })
                Dependencies.shared.add(module: Module { () -> NotificationClient in notificationService })
                Dependencies.shared.add(module: Module { () -> ConversationClient in conversationClient })
                Dependencies.shared.add(module: Module { () -> ConversationsClient in conversationsClient })
                Dependencies.shared.add(module: Module { () -> ChangeTierClient in changeTierClient })
                Dependencies.shared.add(module: Module { () -> AddonsClient in addonClient })
                Dependencies.shared.add(module: Module { () -> hFetchClaimDetailsClient in fetchClaimDetailsClient })
                Dependencies.shared.add(module: Module { () -> CrossSellClient in crossSellClient })
                Dependencies.shared.add(module: Module { () -> InsuranceEvidenceClient in insuranceEvidenceClient })
                Dependencies.shared.add(module: Module { () -> ClaimIntentClient in claimIntentClient })
                Dependencies.shared.add(module: Module { () -> hSubmitClaimFileUploadClient in networkClient })
                Dependencies.shared.add(module: Module { () -> AuthorizationCodeClient in networkClient })
                Dependencies.shared.add(module: Module { () -> PetChipIdClient in petChipIdClient })
                Dependencies.shared.add(module: Module { () -> OnboardingClient in onboardingClient })
                Dependencies.shared.add(module: Module { () -> PuppyGuideClient in puppyGuideClient })
                Dependencies.shared.add(module: Module { () -> YearInReviewClient in yearInReviewClient })
            }
        }
    }

    static func initNetworkClients() async {
        let hApollo = await ApolloClient.createClient()
        Dependencies.shared.add(module: Module { hApollo.octopus })
        Dependencies.shared.add(module: Module { graphHolder })
    }

    /// Creating the holder builds nothing: Kotlin builds the graph on the first read.
    private static let graphHolder: IosGraphHolder = {
        let flavor = Environment.current.flavor
        return IosGraphHolderKt.createIosGraphHolder(
            appFlavor: flavor,
            accessTokenFetcher: KeychainAccessTokenFetcher(),
            deviceIdFetcher: UserDefaultsDeviceIdFetcher(),
            languageSource: CurrentLocaleLanguageSource(),
            networkLogPolicy: NetworkLogPolicy(flavor: flavor)
        )
    }()
}
