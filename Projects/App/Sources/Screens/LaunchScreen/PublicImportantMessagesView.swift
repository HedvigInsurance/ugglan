import AuthenticationCore
import SwiftUI
import hCore
import hCoreUI

struct PublicImportantMessagesView: View {
    let messages: [PublicImportantMessage]
    @State private var showSafariView = false
    @State private var urlLink: URL?
    @State private var scrollVm = InfoCardScrollViewModel(spacing: .padding16)

    var body: some View {
        cards
            .padding(.vertical, messages.isEmpty ? 0 : .padding8)
            .animation(.easeInOut, value: messages)
            .sheet(isPresented: $showSafariView) {
                SafariView(url: $urlLink)
            }
    }

    /// Several messages page sideways, as the important messages do on the home tab.
    @ViewBuilder
    private var cards: some View {
        if messages.count > 1 {
            InfoCardScrollView(items: .constant(messages), vm: scrollVm) { message in
                card(message)
            }
            .transition(.opacity)
        } else if let message = messages.first {
            card(message)
                .transition(.opacity)
        }
    }

    /// One VoiceOver element; a card with a link opens it when activated, as its button does.
    private func card(_ message: PublicImportantMessage) -> some View {
        InfoCard(text: message.message, type: message.severity.notificationType)
            .buttons(message.link.map { link in [.init(buttonTitle: link.text, buttonAction: { open(link) })] } ?? [])
            .accessibilityElement(children: .combine)
            .accessibilityLabel(message.severity.accessibilityPrefix + "\n" + message.message)
            .accessibilityHint(message.link?.text ?? "")
            .accessibilityAddTraits(message.link == nil ? [] : .isLink)
            .accessibilityAction {
                if let link = message.link { open(link) }
            }
    }

    private func open(_ link: PublicImportantMessage.Link) {
        urlLink = link.url
        showSafariView = true
    }
}

extension PublicImportantMessage.Severity {
    fileprivate var notificationType: NotificationType {
        switch self {
        case .info: .info
        case .warning: .attention
        case .error: .error
        }
    }

    /// VoiceOver does not see the card's colour or icon.
    fileprivate var accessibilityPrefix: String {
        switch self {
        case .error: L10n.generalError
        case .warning, .info: L10n.voiceoverNotificationAlert
        }
    }
}

#Preview("Each severity") {
    PublicImportantMessagesView(messages: [
        .init(
            id: "error",
            message: "Logging in is not working right now. We are on it.",
            severity: .error,
            link: .init(url: URL(string: "https://www.hedvig.com")!, text: "Status")
        ),
        .init(
            id: "warning",
            message: "Logging in with BankID is slower than usual right now.",
            severity: .warning,
            link: nil
        ),
        .init(
            id: "info",
            message: "Our phone lines are closed today. Chat with us in the app.",
            severity: .info,
            link: .init(url: URL(string: "https://www.hedvig.com")!, text: "Read more")
        ),
    ])
    .padding()
}

#Preview("No messages") {
    PublicImportantMessagesView(messages: [])
        .padding()
}
