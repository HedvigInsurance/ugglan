import ChatCore
import SwiftUI
import hCore
import hCoreUI

public struct ChatScreen: View {
    let vm: ChatScreenViewModel
    let conversationVm: ChatConversationViewModel
    let messageVm: ChatMessageViewModel
    let crossSellVm: ChatCrossSellViewModel
    @Environment(ChatNavigationViewModel.self) var chatNavigationVm
    @State private var isTargetedForDropdown = false
    @State private var isClosedInfoDismissed = false
    @State private var hasBottomSafeArea = false
    @AccessibilityFocusState private var isChatInputFocused: Bool
    public init(
        vm: ChatScreenViewModel
    ) {
        self.vm = vm
        messageVm = vm.messageVm
        conversationVm = vm.messageVm.conversationVm
        crossSellVm = vm.messageVm.crossSellVm
    }

    /// Like iMessage: with the keyboard down the field sits right on the home indicator's safe area, with it up
    /// a small gap separates it from the keyboard. Devices without a home indicator always get the gap.
    private var inputBottomPadding: CGFloat {
        vm.chatInputVm.keyboardIsShown || !hasBottomSafeArea ? .padding8 : 0
    }

    public var body: some View {
        messagesContainer
            // An overlay so showing it doesn't resize the list.
            .overlay(alignment: .top) {
                if let error = vm.messageVm.error {
                    hText(error, style: .finePrint)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .padding(.padding8)
                        .background(hBackgroundColor.primary)
                        // Colors extend into the safe area; keep the banner below the navigation bar.
                        .clipped()
                        .transition(.opacity.animation(.default))
                } else {
                    loadingPreviousMessages
                }
            }
            .chatBottomBar {
                VStack(spacing: 0) {
                    bottomBanner
                    ChatInputView(vm: vm.chatInputVm, a11yFocus: $isChatInputFocused)
                        .padding(.bottom, inputBottomPadding)
                        .onGeometryChange(for: Bool.self) {
                            $0.safeAreaInsets.bottom > 0
                        } action: {
                            hasBottomSafeArea = $0
                        }
                }
            }
            // Here rather than on the banners, so the list's inset animates with them.
            .animation(.spring, value: showsCrossSell)
            .animation(.spring, value: showsClosedInfo)
            .animation(.spring, value: showsStatusInfo)
            .modifier(
                ChatScreenModifier(
                    vm: vm,
                    messageVm: messageVm,
                    conversationVm: conversationVm,
                    isTargetedForDropdown: $isTargetedForDropdown
                )
            )
            .trackVisibility(as: ChatScreen.self)
            .onChange(of: crossSellVm.recommended?.id) { _, id in
                // Answering the prompt removes the button that VoiceOver is focused on, which
                // would otherwise throw focus back to the top of the conversation with no
                // confirmation that the tap did anything. Guarding on nil keeps the banner
                // appearing from stealing focus.
                if id == nil {
                    isChatInputFocused = true
                } else {
                    // Nothing in the layout moves when a poll inserts the prompt, so VoiceOver
                    // would stay silent on a card the member can act on. The wait lets the
                    // insertion settle -- an announcement posted into it is dropped, not queued.
                    let announcement = crossSellVm.voiceOverAnnouncement
                    Task {
                        await delay(0.25)
                        UIAccessibility.post(notification: .announcement, argument: announcement)
                    }
                }
            }
    }

    @ViewBuilder
    private var loadingPreviousMessages: some View {
        if messageVm.isFetchingPreviousMessages {
            DotsActivityIndicator(.standard)
                .useDarkColor
                .fixedSize()
                .padding(.vertical, .padding8)
                .transition(.opacity)
        }
    }

    private var messagesContainer: some View {
        // The safe area insets are the bars; the list extends under them.
        GeometryReader { geometry in
            messagesList(obscuredInsets: geometry.safeAreaInsets)
                .ignoresSafeArea()
        }
    }

    private func messagesList(obscuredInsets: EdgeInsets) -> some View {
        ChatMessagesView(
            messageIds: messageVm.messages.reversed().map(\.id),
            showsTypingIndicator: messageVm.responseIsBeingGenerated,
            scrollToBottomTrigger: messageVm.scrollToMessage?.id,
            obscuredInsets: obscuredInsets,
            onApproachingTop: { [weak messageVm] in
                Task {
                    await messageVm?.fetchPreviousMessages()
                }
            },
            row: { id in
                // Looked up here so the row observes changes to its message.
                if let message = messageVm.messages.first(where: { $0.id == id }) {
                    messageView(for: message, conversationStatus: conversationVm.conversationStatus)
                        // Hosted cells don't inherit the environment.
                        .environment(chatNavigationVm)
                }
            },
            typingIndicator: {
                HStack {
                    DotsActivityIndicator(.standard)
                        .colorScheme(.dark)
                        .padding(.padding10)
                        .background(hSurfaceColor.Opaque.primary)
                        .clipShape(Capsule())
                    Spacer()
                }
            }
        )
    }

    private func messageView(for message: Message, conversationStatus: ConversationStatus) -> some View {
        VStack(spacing: .padding16) {
            HStack(alignment: .center, spacing: 0) {
                if message.sender == .member {
                    Spacer()
                }
                VStack(alignment: message.sender.alignment.horizontal, spacing: .padding4) {
                    MessageView(message: message, conversationStatus: conversationStatus, vm: vm)

                    messageTimeStamp(message: message)
                        .accessibilityHidden(true)
                }
                if message.sender == .hedvig || message.sender == .automation {
                    Spacer()
                }
            }

            if let disclaimer = message.disclaimer {
                automationBanner(disclaimer: disclaimer)
            }
        }
    }

    private func automationBanner(disclaimer: MessageDisclaimer) -> some View {
        InfoCard(
            title: disclaimer.title,
            text: disclaimer.description,
            type: disclaimer.type == .information ? .neutral : .escalation
        )
        .buttons(
            buttons(for: disclaimer)
        )
    }

    private func buttons(for disclaimer: MessageDisclaimer) -> [InfoCardButtonConfig] {
        if let detailsDescription = disclaimer.detailsDescription {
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
        } else {
            return []
        }
    }

    private func messageTimeStamp(message: Message) -> some View {
        HStack(spacing: 0) {
            if messageVm.lastDeliveredMessage?.id == message.id {
                hText(message.timeStampString)
                hText(" ∙ \(L10n.chatDeliveredMessage)")
                hCoreUIAssets.checkmarkFilled.view
                    .resizable()
                    .frame(width: 16, height: 16)
                    .foregroundColor(hSignalColor.Blue.element)
                    .padding(.leading, .padding2)
            } else if case .failed = message.status {
                hText(L10n.chatFailedToSend)
                hText(" ∙ \(message.timeStampString)")
            } else {
                if message.sender == .automation {
                    hText("\(L10n.chatSenderAutomation) ∙ ")
                } else if message == messageVm.firstHedvigMessageAfterAutomation {
                    hText("\(L10n.chatSenderHedvig) ∙ ")
                }
                hText(message.timeStampString)
            }
        }
        .hTextStyle(.label)
        .foregroundColor(hTextColor.Opaque.secondary)
    }

    // Three independent elements share the slot above the input. An offer takes the slot
    // away from the status message, but sits alongside the closed notice, which tells the
    // member nobody will reply. All three hide while the keyboard is up; the offer and the
    // closed notice come back when it is dismissed, while the status message rides on
    // `shouldShowBanner`, which latches off for the session. Both info cards can also be
    // dismissed by the member; once dismissed they stay hidden while the screen is shown.
    //
    // offer | status | closed | shows               | after keyboard open/close
    // ------+--------+--------+---------------------+--------------------------
    //   -   |   -    |   -    | nothing             | nothing
    //   -   |   x    |   -    | Info                | nothing
    //   -   |   -    |   x    | ClosedInfo          | ClosedInfo
    //   -   |   x    |   x    | ClosedInfo          | ClosedInfo
    //   x   |   -    |   -    | Banner              | Banner
    //   x   |   x    |   -    | Banner              | Banner
    //   x   |   -    |   x    | Banner + ClosedInfo | Banner + ClosedInfo
    //   x   |   x    |   x    | Banner + ClosedInfo | Banner + ClosedInfo
    //
    // Each element is its own conditional rather than a branch of one `if`, so SwiftUI
    // keeps their identities separate and can transition one without reinserting another.
    @ViewBuilder
    private var bottomBanner: some View {
        VStack(spacing: 0) {
            if showsCrossSell {
                hSection {
                    ChatCrossSellBanner(vm: crossSellVm)
                }
                .sectionContainerStyle(.transparent)
                .padding(.bottom, .padding16)
                .transition(
                    .asymmetric(
                        insertion: .move(edge: .bottom).combined(with: .opacity),
                        removal: .move(edge: .bottom).combined(with: .opacity)
                    )
                )
            }
            if showsClosedInfo {
                infoCard(text: L10n.chatConversationClosedInfo) {
                    isClosedInfoDismissed = true
                }
            }
            if showsStatusInfo, let banner = conversationVm.banner {
                infoCard(text: banner) {
                    conversationVm.shouldShowBanner = false
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var showsCrossSell: Bool {
        crossSellVm.recommended != nil && !conversationVm.isKeyboardShown
    }

    private var showsClosedInfo: Bool {
        conversationVm.conversationStatus == .closed && !conversationVm.isKeyboardShown && !isClosedInfoDismissed
    }

    private var showsStatusInfo: Bool {
        crossSellVm.recommended == nil
            && conversationVm.conversationStatus != .closed
            && conversationVm.shouldShowBanner
    }

    private func infoCard(text: Markdown, onDismiss: @escaping () -> Void) -> some View {
        InfoCard(text: "", type: .info)
            .hInfoCardCustomView {
                HStack(alignment: .top, spacing: .padding8) {
                    MarkdownView(
                        config: .init(
                            text: text,
                            fontStyle: .label,
                            color: hSignalColor.Blue.text,
                            linkColor: hSignalColor.Blue.text,
                            linkUnderlineStyle: .single,
                            isSelectable: false
                        ) { url in
                            NotificationCenter.default.post(name: .openDeepLink, object: url)
                        }
                    )
                    .frame(maxWidth: .infinity, alignment: .leading)
                    infoCardDismissButton(action: onDismiss)
                }
            }
            .hInfoCardLayoutStyle(.bannerStyle)
            .transition(
                .asymmetric(
                    insertion: .move(edge: .bottom).combined(with: .opacity),
                    removal: .move(edge: .bottom).combined(with: .opacity)
                )
            )
    }

    private func infoCardDismissButton(action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(.spring) {
                action()
            }
            // The card (and the focused button) is removed, which would otherwise send
            // VoiceOver focus back to the top of the screen.
            isChatInputFocused = true
        } label: {
            hCoreUIAssets.closeSmall.view
                .resizable()
                .frame(width: 20, height: 20)
                .foregroundColor(hSignalColor.Blue.text)
                // Keeps a 44pt hit area without growing the banner.
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(-.padding12)
        .accessibilityLabel(L10n.generalCloseButton)
    }
}

struct ChatScreenModifier: ViewModifier {
    let vm: ChatScreenViewModel
    let messageVm: ChatMessageViewModel
    let conversationVm: ChatConversationViewModel
    @Environment(ChatNavigationViewModel.self) var chatNavigationVm
    @Binding var isTargetedForDropdown: Bool
    @State private var showSubtitle = false
    func body(content: Content) -> some View {
        content
            .task {
                messageVm.chatNavigationVm = chatNavigationVm
            }
            .configureTitleView(
                title: conversationVm.title,
                subTitle: showSubtitle ? (conversationVm.subTitle ?? " ") : " ",
                onTitleTap: { [weak conversationVm, weak chatNavigationVm] in
                    if let claimId = conversationVm?.claimId {
                        chatNavigationVm?.showClaimDetail(claimId: claimId)
                    }
                }
            )
            .onAppear {
                Task {
                    await vm.startFetchingNewMessages()
                }
            }
            .task {
                await delay(0.4)
                showSubtitle = true
            }
            .fileDrop(isTargetedForDropdown: $isTargetedForDropdown) { file in
                Task {
                    let message = Message(type: .file(file: file))
                    await messageVm.send(message: message)
                }
            }
    }
}

extension MessageSender {
    var alignment: Alignment {
        switch self {
        case .member: return .trailing
        case .hedvig, .automation: return .leading
        }
    }
}

extension View {
    /// On iOS 26+ a `safeAreaBar`, whose scroll edge effect blurs the rows behind the bar. Before iOS 26 a
    /// `safeAreaInset` with a material background.
    @ViewBuilder
    fileprivate func chatBottomBar(@ViewBuilder content: () -> some View) -> some View {
        if #available(iOS 26.0, *) {
            safeAreaBar(edge: .bottom, spacing: 0, content: content)
        } else {
            safeAreaInset(edge: .bottom, spacing: 0) {
                content()
                    .background {
                        ChatBottomBarBackground()
                            .ignoresSafeArea()
                    }
            }
        }
    }
}

/// The bar's background before iOS 26.
private struct ChatBottomBarBackground: View {
    @State private var opacity: Double = 0

    var body: some View {
        Rectangle()
            .fill(.regularMaterial)
            .opacity(opacity)
            .animation(.easeOut, value: opacity)
            .task {
                await delay(0.3)
                opacity = 1
            }
    }
}
