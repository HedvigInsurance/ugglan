import AuthenticationCore
import AuthenticationUI
import Combine
import Environment
import Market
import SwiftUI
import hCore
import hCoreUI

struct NotLoggedInView: View {
    let vm: NotLoggedViewModel
    @SwiftUI.Environment(\.scenePhase) private var scenePhase
    @State private var locale = Localization.Locale.currentLocale.value
    @State private var returnsFromBackground = 0

    private struct MessagesLoad: Equatable {
        let locale: Localization.Locale
        let returnsFromBackground: Int
    }

    var body: some View {
        ZStack {
            LoginVideoView().ignoresSafeArea()
            contentView
                .environment(\.colorScheme, .light)
        }
        .modifier(BankIDSandboxToggle())
        .onReceive(Localization.Locale.currentLocale) { locale = $0 }
        // Only leaving the background counts, not a brief interruption such as the BankID app or Control Center.
        .onChange(of: scenePhase) { oldPhase, newPhase in
            if oldPhase == .background && newPhase != .background { returnsFromBackground += 1 }
        }
        // Loads on appearing, then again for a new language or a return from the background.
        .task(id: MessagesLoad(locale: locale, returnsFromBackground: returnsFromBackground)) {
            await vm.loadImportantMessages()
        }
    }

    @ViewBuilder
    private var contentView: some View {
        switch vm.viewState {
        case .loading:
            EmptyView()
        case .language:
            loadedContent
        }
    }

    /// Leaves the top half to the logo `MainNavigation` draws over the middle of the screen; the messages and buttons
    /// scroll below it when they do not fit.
    private var loadedContent: some View {
        GeometryReader { proxy in
            hForm {
                hSection { messages }
            }
            .hFormContentPosition(.bottom)
            .hFormBottomBackgroundColor(.transparent)
            .hFormIgnoreBottomPadding
            // When the content scrolls the login buttons can start below the fold: show that the screen scrolls.
            .scrollIndicatorsFlash(trigger: vm.importantMessages)
            .hFormAttachToBottom {
                hSection { buttons }
            }
            .padding(.top, proxy.size.height / 2 + .padding16)
            .overlay(alignment: .top) {
                hSection { languageButton }
            }
        }
        .sectionContainerStyle(.transparent)
    }

    private var languageButton: some View {
        HStack {
            Spacer()
            Button {
                vm.showLanguagePicker = true
            } label: {
                Localization.Locale.currentLocale.value.icon
                    .padding(.padding8)
                    .accessibilityLabel(L10n.voiceoverSelectLanguage)
            }
        }
    }

    private var messages: some View {
        PublicImportantMessagesView(messages: vm.importantMessages)
    }

    private var buttons: some View {
        VStack {
            hButton(
                .large,
                .primary,
                content: .init(title: L10n.bankidLoginTitle)
            ) { vm.showLogin = true }
            hButton(
                .large,
                .ghost,
                content: .init(title: L10n.marketingGetHedvig)
            ) { vm.onOnBoardPressed() }
            .accessibilityAddTraits(.isLink)
        }
    }
}

private struct BankIDSandboxToggle: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        if BankIDSandboxState.isAvailable {
            content.onTapGesture(count: 3) { toggle() }
                .accessibilityAddTraits(.isButton)
        } else {
            content
        }
    }

    @MainActor
    private func toggle() {
        BankIDSandboxState.isEnabled.toggle()
        let isEnabled = BankIDSandboxState.isEnabled
        Toasts.shared.displayToastBar(
            toast: .init(
                type: isEnabled ? .attention : .neutral,
                text: "BankID sandbox \(isEnabled ? "on" : "off")"
            )
        )
    }
}

struct NotLoggedInView_Previews: PreviewProvider {
    static var previews: some View {
        NotLoggedInView(vm: .init(publicImportantMessagesClient: PublicImportantMessagesClientDemo()))
    }
}

@MainActor
@Observable
class NotLoggedViewModel {
    var viewState: ViewState = .loading
    var showLanguagePicker = false
    var showLogin = false
    /// There is no error state before login: a failed first load shows nothing.
    var importantMessages: [PublicImportantMessage] = []
    let router = NavigationRouter()
    @ObservationIgnored var cancellables = Set<AnyCancellable>()
    @ObservationIgnored private let publicImportantMessagesClient: PublicImportantMessagesClient

    init(publicImportantMessagesClient: PublicImportantMessagesClient = Dependencies.shared.resolve()) {
        self.publicImportantMessagesClient = publicImportantMessagesClient
        Task { @MainActor [weak self] in
            self?.viewState = .language
        }

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(openDeeplingLink),
            name: .openDeepLink,
            object: nil
        )
    }

    @objc func openDeeplingLink(_ notification: Notification) {
        if let url = notification.object as? URL {
            if url.relativePath.contains("login-failure") {
                router.push(AuthenticationRouterType.error(message: L10n.authenticationBankidLoginError))
            }
        }
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    /// A failure keeps the list shown; the Kotlin read logs it. The answer to a cancelled load is dropped, as it may be
    /// in the previous language.
    func loadImportantMessages() async {
        guard let messages = try? await publicImportantMessagesClient.getMessages(), !Task.isCancelled else { return }
        importantMessages = messages
    }

    @MainActor
    func onOnBoardPressed() {
        var webUrl = Environment.current.webBaseURL
        webUrl.appendPathComponent(Localization.Locale.currentLocale.value.webPath)
        webUrl.appendPathComponent(Localization.Locale.currentLocale.value.priceQoutePath)
        webUrl =
            webUrl
            .appending("utm_source", value: "ios")
            .appending("utm_medium", value: "hedvig-app")
            .appending("utm_campaign", value: "se")
        Task { await Dependencies.urlOpener.open(webUrl) }
    }

    enum ViewState {
        case loading
        case language
    }
}
