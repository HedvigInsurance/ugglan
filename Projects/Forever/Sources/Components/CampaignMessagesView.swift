import SwiftUI
import hCore
import hCoreUI

struct CampaignMessagesView: View {
    let campaignMessages: [ForeverCampaignMessage]
    @State private var scrollVm = InfoCardScrollViewModel(spacing: .padding16)

    var body: some View {
        if !campaignMessages.isEmpty {
            hSection { cards }
                .sectionContainerStyle(.transparent)
                .padding(.top, .padding8)
        }
    }

    /// Several messages page sideways, as the info cards do on the home tab.
    @ViewBuilder private var cards: some View {
        if campaignMessages.count == 1, let campaignMessage = campaignMessages.first {
            card(for: campaignMessage)
        } else {
            InfoCardScrollView(items: .constant(campaignMessages), vm: scrollVm) { campaignMessage in
                card(for: campaignMessage)
            }
        }
    }

    private func card(for campaignMessage: ForeverCampaignMessage) -> some View {
        InfoCard(text: campaignMessage.message, type: .campaign)
            .buttons(
                campaignMessage.linkInfo.map { linkInfo in
                    [
                        .init(
                            buttonTitle: linkInfo.buttonText,
                            buttonAction: {
                                NotificationCenter.default.post(name: .openDeepLink, object: linkInfo.url)
                            }
                        )
                    ]
                } ?? []
            )
    }
}

#Preview("With button") {
    CampaignMessagesView(
        campaignMessages: [
            .init(
                id: "with-button",
                message: "Invite a friend before 31 December and you both get double the discount.",
                linkInfo: .init(url: URL(string: "https://www.hedvig.com")!, buttonText: "Read more")
            )
        ]
    )
}

#Preview("Without button") {
    CampaignMessagesView(
        campaignMessages: [
            .init(
                id: "without-button",
                message: "Invite a friend before 31 December and you both get double the discount.",
                linkInfo: nil
            )
        ]
    )
}

#Preview("Long text, several") {
    CampaignMessagesView(
        campaignMessages: [
            .init(
                id: "long",
                message: String(
                    repeating: "Invite a friend before 31 December and you both get double the discount. ",
                    count: 5
                ),
                linkInfo: .init(url: URL(string: "https://www.hedvig.com")!, buttonText: "Read more")
            ),
            .init(
                id: "second",
                message: "A second campaign pages in next to the first one.",
                linkInfo: nil
            ),
        ]
    )
}
