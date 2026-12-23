import ChatCore
import SwiftUI
import hCore
import hCoreUI

struct DisclaimerInfoView: View {
    let disclaimer: MessageDisclaimer
    @Environment(ChatNavigationViewModel.self) var chatNavigationVm

    var body: some View {
        InfoCard(
            title: disclaimer.title,
            text: disclaimer.description,
            type: .neutral
        )
        .buttons(
            buttons(for: disclaimer)
        )
        .hInfoCardTransparentBackground()
    }

    private func buttons(for disclaimer: MessageDisclaimer) -> [InfoCardButtonConfig] {
        guard let detailsDescription = disclaimer.detailsDescription else {
            return []
        }
        return [
            .init(
                buttonTitle: L10n.automatedMessageInfoCardButton,
                buttonAction: { [weak chatNavigationVm] in
                    chatNavigationVm?.isAutomationMessagePresented = .init(
                        title: disclaimer.detailsTitle,
                        description: detailsDescription
                    )
                }
            )
        ]
    }
}
