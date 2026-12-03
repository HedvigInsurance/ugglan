import SwiftUI
import hCore
import hCoreUI

struct CampaignMessagesView: View {
    let campaignMessages: [ForeverCampaignMessage]

    var body: some View {
        if !campaignMessages.isEmpty {
            hSection {
                VStack(spacing: .padding8) {
                    ForEach(campaignMessages) { campaignMessage in
                        CampaignMessageView(campaignMessage: campaignMessage)
                    }
                }
            }
            .sectionContainerStyle(.transparent)
            .padding(.top, .padding8)
        }
    }
}

private struct CampaignMessageView: View {
    let campaignMessage: ForeverCampaignMessage
    @State private var showSafariView = false
    @State private var urlLink: URL?

    var body: some View {
        if let linkInfo = campaignMessage.linkInfo {
            InfoCard(text: campaignMessage.message, type: .campaign)
                .buttons(
                    [
                        .init(
                            buttonTitle: linkInfo.buttonText,
                            buttonAction: {
                                urlLink = linkInfo.url
                                showSafariView = true
                            }
                        )
                    ]
                )
                .sheet(isPresented: $showSafariView) {
                    SafariView(url: $urlLink)
                }
        } else {
            InfoCard(text: campaignMessage.message, type: .campaign)
        }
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

#Preview("Long text, stacked") {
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
                message: "A second campaign stacks under the first one.",
                linkInfo: nil
            ),
        ]
    )
}
