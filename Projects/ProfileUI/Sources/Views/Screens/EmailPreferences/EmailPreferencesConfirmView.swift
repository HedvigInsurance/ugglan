import ProfileCore
import SwiftUI
import hCore
import hCoreUI

struct EmailPreferencesConfirmView: View {
    let vm: MemberSubscriptionPreferenceViewModel
    @Environment(ProfileNavigationViewModel.self) var profileNavigationVm

    var body: some View {
        GenericErrorView(
            title: vm.isUnsubscribed ? L10n.SettingsScreen.subscribeTitle : L10n.General.areYouSure,
            description: vm.isUnsubscribed
                ? L10n.SettingsScreen.subscribeDescription : L10n.SettingsScreen.unsubscribeDescription,
            formPosition: .compact,
            attachContentToBottom: true
        )
        .hStateViewButtonConfig(
            .init(
                actionButtonAttachedToBottom:
                    .init(
                        buttonTitle: vm.isUnsubscribed
                            ? L10n.SettingsScreen.subscribeButton : L10n.SettingsScreen.confirmUnsubscribe,
                        buttonAction: {
                            Task {
                                await vm.toggleSubscription()
                                profileNavigationVm.isConfirmEmailPreferencesPresented = false
                            }
                        }
                    ),
                dismissButton: .init(
                    buttonTitle: L10n.generalCloseButton,
                    buttonAction: {
                        profileNavigationVm.isConfirmEmailPreferencesPresented = false
                    }
                )
            )
        )
        .hButtonIsLoading(vm.isLoading)
    }
}

#Preview {
    EmailPreferencesConfirmView(vm: .init())
}
