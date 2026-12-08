import AppStateContainer
import AuthenticationCore
import AuthenticationUI
import Environment
import ProfileCore
import SwiftUI
import hCore
import hCoreUI

struct InformationScreen: View {
    @State var showSubmitBugAlert = false
    @State var hasPressedSubmitBugOk = false
    @State private var vm = InformationViewModel()
    let store: ProfileStore = globalAppStateContainer.get()

    var body: some View {
        hForm {
            VStack(spacing: .padding24) {
                legalItemsSection
                appInfoItemsSection
            }
            .padding(.top, .padding8)
        }
        .sectionContainerStyle(.transparent)
        .hWithoutHorizontalPadding([.row, .divider])
        .hFormAlwaysAttachToBottom {
            submitBugButton
                .sectionContainerStyle(.transparent)
        }
    }

    private var legalItemsSection: some View {
        hSection(legalItems, id: \.title) { item in
            hRow {
                hText(item.title)
                Spacer()
            }
            .withCustomAccessory {
                hCoreUIAssets.arrowNorthEast.view
            }
            .onTap {
                Task { await Dependencies.urlOpener.open(item.url) }
            }
        }
    }

    private var appInfoItemsSection: some View {
        hSection(appInfoItems, id: \.title) { item in
            hRow {
                HStack {
                    hText(item.title)
                        .foregroundColor(hTextColor.Opaque.primary)
                    Spacer()
                    hText(item.subtitle, style: .body1)
                        .minimumScaleFactor(0.2)
                        .lineLimit(1)
                        .foregroundColor(hTextColor.Opaque.secondary)
                }
            }
            .withEmptyAccessory
            .onTap {
                UIPasteboard.general.string = item.subtitle
                showToaster()
            }
            .hRowContentAlignment(.center)
        }
        .withHeader(
            title: "",
            extraView: (
                view: hPill(
                    text: L10n.profileAppInfo,
                    color: .blue,
                    colorLevel: .one,
                    withBorder: false
                )
                .asAnyView, alignment: .top
            )
        )
    }

    private var submitBugButton: some View {
        let memberId = store.memberDetails?.id ?? ""
        let systemVersion = UIDevice.current.systemVersion
        let deviceId = vm.deviceId ?? "N/A"
        return OpenEmailClientButton(
            options: EmailOptions(
                recipient: "ios@hedvig.com",
                subject: L10n.AppInfo.SubmitBug.prefilledLetterSubject,
                body: L10n.AppInfo.SubmitBug.prefilledLetterBody(
                    memberId,
                    deviceId,
                    Bundle.main.appVersion,
                    systemVersion
                )
            ),
            buttonText: L10n.AppInfo.SubmitBug.button,
            hasAcceptedAlert: $hasPressedSubmitBugOk,
            hasPressedButton: {
                showSubmitBugAlert = true
            },
            buttonSize: .secondary
        )
        .environment(OTPState())
        .detent(presented: $showSubmitBugAlert) {
            SubmitBugWarningScreen(
                onContinue: {
                    showSubmitBugAlert = false
                    // The email client picker can't present until the sheet has finished dismissing.
                    // Toggled, as the button only reacts to changes and the member may come back again.
                    Task {
                        await delay(0.5)
                        hasPressedSubmitBugOk.toggle()
                    }
                },
                onCancel: {
                    showSubmitBugAlert = false
                },
                onWriteToUs: {
                    showSubmitBugAlert = false
                    NotificationCenter.default.post(name: .openChat, object: ChatType.newConversation)
                }
            )
        }
    }

    private func showToaster() {
        Toasts.shared.displayToastBar(
            toast: .init(
                type: .campaign,
                icon: hCoreUIAssets.checkmark.view,
                text: L10n.General.copied
            )
        )
    }
}

extension InformationScreen {
    fileprivate var legalItems: [LegalItem] {
        let baseURL = Environment.current.webBaseURL
        let locale = Localization.Locale.currentLocale.value
        let webPath = locale.webPath
        return [
            LegalItem(
                title: L10n.legalPrivacyPolicy,
                url: locale.privacyPolicyURL
            ),
            LegalItem(
                title: L10n.legalPrivacyPolicyApp,
                url: locale.appPrivacyPolicyURL
            ),
            LegalItem(
                title: L10n.legalInformation,
                url: baseURL.appendingPathComponent("\(webPath)/hedvig/legal")
            ),
            LegalItem(
                title: L10n.legalA11Y,
                url: baseURL.appendingPathComponent("\(webPath)/\(locale.accessibilityPath)")
            ),
        ]
    }

    fileprivate var appInfoItems: [AppInfoItem] {
        let profileStore: ProfileStore = globalAppStateContainer.get()
        var appInfoItems = [AppInfoItem]()
        if let memberId = profileStore.memberDetails?.id {
            appInfoItems.append(AppInfoItem(title: L10n.profileAboutAppMemberId, subtitle: memberId))
        }
        let appVersion = Bundle.main.appVersion
        appInfoItems.append(.init(title: L10n.profileAboutAppVersion, subtitle: appVersion))
        if let deviceId = vm.deviceId {
            appInfoItems.append(.init(title: L10n.AppInfo.deviceIdLabel, subtitle: deviceId))
        }
        return appInfoItems
    }
}

@MainActor
@Observable
class InformationViewModel {
    var deviceId: String?
    @ObservationIgnored @Inject private var profileClient: ProfileClient

    init() {
        Task {
            let deviceId = await profileClient.getDeviceIdentifier()
            self.deviceId = deviceId
        }
    }
}

private struct LegalItem {
    let title: String
    let url: URL
}

private struct AppInfoItem {
    let title: String
    let subtitle: String
}

extension Localization.Locale {
    fileprivate var accessibilityPath: String {
        switch self {
        case .sv_SE: return "hjalp/tillganglighet"
        case .en_SE: return "help/accessibility"
        }
    }
}
