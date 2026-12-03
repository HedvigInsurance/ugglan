import Environment
import SwiftUI
import hCore
import hCoreUI

@MainActor
@Observable
public class ForeverNavigationViewModel {
    var isChangeCodePresented = false
    var foreverData: ForeverData?
    var campaignMessages: [ForeverCampaignMessage] = []
    @ObservationIgnored @Inject var foreverService: ForeverClient
    var viewState: ProcessingState = .loading

    /// Loads the referral data and the campaign messages side by side. The referral data drives the screen state on
    /// its own, so it shows as soon as it arrives, whatever happens to the campaign messages.
    func reload() async {
        async let campaignMessages: Void = fetchCampaignMessages()
        await fetchForeverData()
        await campaignMessages
    }

    /// The campaign messages are decoration on top of the referral data: any failure only hides them, and never
    /// touches `viewState`.
    func fetchCampaignMessages() async {
        do {
            campaignMessages = try await foreverService.getCampaignMessages()
        } catch {
            campaignMessages = []
        }
    }

    func fetchForeverData() async {
        if foreverData == nil {
            withAnimation {
                viewState = .loading
            }
        }
        do {
            let data = try await foreverService.getMemberReferralInformation()
            foreverData = data
            withAnimation {
                viewState = .success
            }
        } catch let exception {
            withAnimation {
                viewState = .error(errorMessage: exception.localizedDescription)
            }
        }
    }

    func shareCode(code: String, modalPresentationWrapperVM: ModalPresentationSourceWrapperViewModel) {
        let discount = foreverData?.monthlyDiscountPerReferral.formattedAmount
        let url =
            "\(Environment.current.webBaseURL)/\(hCore.Localization.Locale.currentLocale.value.webPath)/forever/\(code)"
        let message = L10n.referralSmsMessage(discount ?? "", url)

        let activityVC = UIActivityViewController(
            activityItems: [message as Any],
            applicationActivities: nil
        )
        modalPresentationWrapperVM.present(activity: activityVC)
    }
}

enum ForeverRouterActions {
    case success
}

extension ForeverRouterActions: TrackingViewNameProtocol {
    var nameForTracking: String {
        switch self {
        case .success:
            return .init(describing: SuccessScreen.self)
        }
    }
}

public struct ForeverNavigation: View {
    @SwiftUI.Environment(NavigationRouter.self) var router
    private let changeCodeRouter = NavigationRouter()
    @State var foreverNavigationVm = ForeverNavigationViewModel()
    let useOwnNavigation: Bool

    public init(useOwnNavigation: Bool) {
        self.useOwnNavigation = useOwnNavigation
    }

    public var body: some View {
        Group {
            if useOwnNavigation {
                hNavigationStack(
                    router: router,
                    tracking: ForeverNavigationDetentType.forever
                ) {
                    ForeverView()
                        .navigationTitle(L10n.ReferralsInfoSheet.headline)
                }
            } else {
                ForeverView()
                    .navigationTitle(L10n.ReferralsInfoSheet.headline)
            }
        }
        .detent(
            presented: $foreverNavigationVm.isChangeCodePresented,
            presentationStyle: .detent(style: [.height])
        ) {
            ChangeCodeView(foreverNavigationVm: foreverNavigationVm)
                .routerDestination(for: ForeverRouterActions.self, options: .hidesBackButton) { routerAction in
                    switch routerAction {
                    case .success:
                        SuccessScreen(title: L10n.ReferralsChange.codeChanged, formPosition: .compact)
                            .onAppear {
                                Task {
                                    await delay(2)
                                    changeCodeRouter.dismiss()
                                }
                            }
                    }
                }
                .navigationTitle(L10n.ReferralsChange.changeCode)
                .embededInNavigation(
                    router: changeCodeRouter,
                    options: [.navigationType(type: .large), .extendedNavigationWidth],
                    tracking: ForeverNavigationDetentType.changeCode
                )
        }
        .environment(foreverNavigationVm)
    }
}

private enum ForeverNavigationDetentType: TrackingViewNameProtocol {
    var nameForTracking: String {
        switch self {
        case .forever:
            return .init(describing: ForeverView.self)
        case .changeCode:
            return .init(describing: ChangeCodeView.self)
        }
    }

    case forever
    case changeCode
}

#Preview {
    ForeverNavigation(useOwnNavigation: true)
        .environment(NavigationRouter())
}
