import AppStateContainer
import ChatCore
import Combine
import Kingfisher
import SwiftUI
import hCore

@MainActor
@Observable
public class ChatConversationViewModel {
    var conversationStatus: ConversationStatus = .open
    @ObservationIgnored var conversationId: String?
    @ObservationIgnored var claimId: String?
    var banner: Markdown?
    var shouldShowBanner = true
    var title: String = L10n.chatTitle
    var subTitle: String?
    var isKeyboardShown = false
}

@MainActor
@Observable
public class ChatMessageViewModel {
    let chatService: ChatServiceProtocol
    @ObservationIgnored weak var chatNavigationVm: ChatNavigationViewModel?
    let conversationVm: ChatConversationViewModel
    let crossSellVm: ChatCrossSellViewModel
    @ObservationIgnored private var hasNext: Bool?
    @ObservationIgnored var haveSentAMessage = false
    @ObservationIgnored private var sendingMessagesIds = [String]()
    @ObservationIgnored private var addedMessagesIds: [String] = []

    var scrollToMessage: Message?
    var lastDeliveredMessage: Message?
    var messages: [Message] = [] {
        didSet {
            if hasAutomation {
                firstHedvigMessageAfterAutomation = messages.last(where: { $0.sender == .hedvig })
            }
        }
    }
    var responseIsBeingGenerated: Bool = false
    var isFetchingPreviousMessages = false
    var error: String?
    @ObservationIgnored private var hasAutomation: Bool = false
    private(set) var firstHedvigMessageAfterAutomation: Message?

    public init(
        chatService: ChatServiceProtocol
    ) {
        self.chatService = chatService
        conversationVm = .init()
        crossSellVm = .init(chatService: chatService)
    }

    @MainActor
    func fetchPreviousMessages(retry withAutomaticRetry: Bool = true) async {
        if let hasNext, hasNext, !isFetchingPreviousMessages {
            do {
                isFetchingPreviousMessages = true
                let chatData = try await chatService.getPreviousMessages()
                let newMessages = chatData.messages.filterNotAddedIn(list: addedMessagesIds)

                if newMessages.contains(where: { $0.sender == .automation }) {
                    hasAutomation = true
                }

                // Not animated: older messages are added above the visible ones, and animating
                // that insertion makes the scroll view visibly jump.
                self.messages.append(contentsOf: newMessages)
                self.messages.sort(by: { $0.sentAt > $1.sentAt })
                self.lastDeliveredMessage = self.messages.first(where: {
                    $0.sender == .member && !$0.status.isFailed
                })
                conversationVm.banner = chatData.banner
                conversationVm.conversationStatus = chatData.conversationStatus ?? .open
                addedMessagesIds.append(contentsOf: newMessages.compactMap(\.id))
                self.hasNext = chatData.hasPreviousMessage
                isFetchingPreviousMessages = false
                self.error = nil
            } catch let error {
                if withAutomaticRetry {
                    self.error = error.localizedDescription
                    await delay(2)
                    isFetchingPreviousMessages = false
                    await fetchPreviousMessages()
                } else {
                    isFetchingPreviousMessages = false
                }
            }
        }
    }

    @MainActor
    func fetchMessages() async {
        // skip if have message that are in process of sending
        if sendingMessagesIds.isEmpty {
            do {
                let store: ChatStore = globalAppStateContainer.get()
                let chatData = try await chatService.getNewMessages()
                // Not animated on the first fetch, which fills an empty chat. The list applies row changes without
                // animation either way; this is for the SwiftUI content that reads these properties (the typing
                // indicator, the "Delivered" line).
                let animation: Animation? = hasNext == nil ? nil : .default
                withAnimation(animation) {
                    responseIsBeingGenerated = chatData.responseIsBeingGenerated
                }
                conversationVm.conversationId = chatData.conversationId
                let newMessages = chatData.messages.filterNotAddedIn(list: addedMessagesIds)
                if newMessages.contains(where: { $0.sender == .automation }) {
                    hasAutomation = true
                }

                // A poll with nothing new must not write to `messages` or `lastDeliveredMessage`: every visible row
                // observes them and would re-render. The first fetch always runs, to add the stored failed messages.
                if !newMessages.isEmpty || hasNext == nil {
                    withAnimation(animation) {
                        self.messages.append(contentsOf: newMessages)

                        if hasNext == nil {
                            if let conversationId = conversationVm.conversationId,
                                let failedMessages = store.failedMessages[conversationId]
                            {
                                self.messages.insert(contentsOf: failedMessages.reversed(), at: 0)
                                addedMessagesIds.append(contentsOf: failedMessages.compactMap(\.id))
                            }
                        }
                        self.messages.sort(by: { $0.sentAt > $1.sentAt })
                        self.lastDeliveredMessage = self.messages.first(where: {
                            $0.sender == .member && !$0.status.isFailed
                        })
                    }
                }
                conversationVm.banner = chatData.banner
                conversationVm.conversationStatus = chatData.conversationStatus ?? .open
                addedMessagesIds.append(contentsOf: newMessages.compactMap(\.id))

                if hasNext == nil {
                    hasNext = chatData.hasPreviousMessage
                }
                conversationVm.title = chatData.title ?? L10n.chatTitle
                conversationVm.subTitle = chatData.subtitle
                conversationVm.claimId = chatData.claimId
                await crossSellVm.handle(
                    showCrossSales: chatData.showCrossSales,
                    conversationId: chatData.conversationId
                )
                self.error = nil
            } catch let error {
                // We ignore this errors since we will fetch this every 5 seconds
                if messages.count == 0 {
                    self.error = error.localizedDescription
                }
            }
        }
    }

    private func sendToClient(message: Message) async {
        if !sendingMessagesIds.contains(message.id) {
            sendingMessagesIds.append(message.id)
            do {
                let sentMessage = try await chatService.send(message: message)
                let store: ChatStore = globalAppStateContainer.get()
                store.clearFailedMessage(conversationId: conversationVm.conversationId ?? "", message: message)
                await handleSuccessAdding(for: sentMessage, to: message)
                haveSentAMessage = true
            } catch let ex {
                await handleSendFail(for: message, with: ex.localizedDescription)
            }
            sendingMessagesIds.removeAll(where: { $0 == message.id })
        }
    }

    @MainActor
    func send(message: Message) async {
        handleAddingLocal(for: message)
        await sendToClient(message: message)
        if conversationVm.title == L10n.chatNewConversationTitle {
            await fetchMessages()
        }
    }

    @MainActor
    func retrySending(message: Message) async {
        await sendToClient(message: message)
    }

    private func handleAddingLocal(for message: Message) {
        let store: ChatStore = globalAppStateContainer.get()
        if !store.askedForPushNotificationsPermission {
            store.checkPushNotificationStatus()
            Task { @MainActor in
                await chatNavigationVm?.checkForPushNotificationStatus()
            }
        }
        withAnimation {
            messages.insert(message, at: 0)
        }
        addedMessagesIds.append(message.id)
        Task { [weak self] in
            await delay(0.1)
            self?.scrollToMessage = message
        }
    }

    @MainActor
    private func handleSuccessAdding(for remoteMessage: Message, to localMessage: Message) async {
        // Before the thumbnail is stored, so a poll that resumes meanwhile doesn't add the remote message as new.
        addedMessagesIds.append(remoteMessage.id)
        switch localMessage.type {
        case let .file(file):
            if file.mimeType.isImage {
                switch file.source {
                case let .localFile(results):
                    if let results, let data = try? await results.itemProvider.getData().data {
                        await storeThumbnail(from: data, forKey: remoteMessage.id)
                    }
                case .url:
                    break
                case let .data(data):
                    await storeThumbnail(from: data, forKey: remoteMessage.id)
                }
            }
        default:
            break
        }
        // A poll that was in flight when the message was sent may have added the remote message already. Message ids
        // must stay unique: the message list's data source raises an exception on duplicates.
        if remoteMessage.id != localMessage.id {
            messages.removeAll(where: { $0.id == remoteMessage.id })
        }

        // replace local message with remote one
        if let index = messages.firstIndex(where: { $0.id == localMessage.id }) {
            withAnimation {
                messages[index] = remoteMessage
                self.messages.sort(by: { $0.sentAt > $1.sentAt })
            }
        }

        // add some delay so it looks smoother
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            withAnimation {
                self?.lastDeliveredMessage = self?.messages
                    .first(where: { $0.sender == .member && !$0.status.isFailed })
            }
        }
    }

    @MainActor
    private func handleSendFail(for message: Message, with error: String) async {
        if let index = messages.firstIndex(where: { $0.id == message.id }) {
            let newMessage = message.asFailed(with: error)
            let oldMessage = messages[index]
            switch oldMessage.status {
            case .failed:
                break
            default:
                messages[index] = newMessage
                let store: ChatStore = globalAppStateContainer.get()
                switch newMessage.type {
                case let .file(file):
                    if let newFile = try? await file.getAsData() {
                        let fileMessage = newMessage.copyWith(type: .file(file: newFile))
                        store.setFailedMessage(
                            conversationId: conversationVm.conversationId ?? "",
                            message: fileMessage
                        )
                    }
                default:
                    store.setFailedMessage(
                        conversationId: conversationVm.conversationId ?? "",
                        message: newMessage
                    )
                }
            }
        }
    }

    func deleteFailed(message: Message) {
        let store: ChatStore = globalAppStateContainer.get()
        withAnimation {
            self.messages.removeAll(where: { $0.id == message.id })
        }
        store.clearFailedMessage(conversationId: conversationVm.conversationId ?? "", message: message)
    }

    /// Caches the sent image's thumbnail for `ChatFileView` (same processor). `ImageCache.store` doesn't downsample.
    private func storeThumbnail(from data: Data, forKey key: String) async {
        let thumbnail =
            await Task.detached(priority: .utility) { () -> UIImage? in
                let processor = DownsamplingImageProcessor(size: CGSize(width: 300, height: 300))
                var options = KingfisherParsedOptionsInfo(nil)
                options.processor = processor
                return processor.process(item: .data(data), options: options)
            }
            .value
        guard let thumbnail else { return }
        var options = KingfisherParsedOptionsInfo(nil)
        options.processor = DownsamplingImageProcessor(size: CGSize(width: 300, height: 300))
        try? await ImageCache.default.store(thumbnail, forKey: key, options: options)
    }
}

@MainActor
@Observable
public class ChatScreenViewModel {
    let chatInputVm: ChatInputViewModel = .init()
    let messageVm: ChatMessageViewModel

    @ObservationIgnored private var pollTimerCancellable: AnyCancellable?
    @ObservationIgnored var hideBannerCancellable: AnyCancellable?
    @ObservationIgnored private var openDeepLinkCancellable: AnyCancellable?
    @ObservationIgnored private var applicationStateCancellable: [AnyCancellable] = []

    public init(
        chatService: ChatServiceProtocol
    ) {
        messageVm = .init(chatService: chatService)

        chatInputVm.sendMessage = { [weak self] message in
            Task { [weak self] in
                if Dependencies.featureFlags().isDemoMode {
                    switch message.type {
                    case let .file(file):
                        if let newFile = file.getAsDataFromUrl() {
                            let fileMessage = message.copyWith(type: .file(file: newFile))
                            await self?.messageVm.send(message: fileMessage)
                        }
                    default:
                        await self?.messageVm.send(message: message)
                    }
                } else {
                    await self?.messageVm.send(message: message)
                }
            }
        }

        let chatInputVm = chatInputVm
        hideBannerCancellable = chatInputVm.publisher(for: \.showBottomMenu)
            .combineLatest(chatInputVm.publisher(for: \.keyboardIsShown))
            .dropFirst()
            .sink { [weak self] showBottomMenu, isKeyboardShown in
                let shouldShowBanner = !showBottomMenu && !isKeyboardShown
                if self?.messageVm.conversationVm.shouldShowBanner != false {
                    withAnimation {
                        self?.messageVm.conversationVm.shouldShowBanner = shouldShowBanner
                    }
                }
                // The cross-sell prompt yields to the keyboard only, and unlike the two
                // info cards it comes back when the keyboard goes away.
                self?.messageVm.conversationVm.isKeyboardShown = isKeyboardShown
            }

        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            AskForRating().askAccordingToTheNumberOfSessions()
        }
        log.addUserAction(type: .click, name: "Chat open", error: nil, attributes: nil)
        // A cancellable rather than an observer token: it unsubscribes when the model is freed, which a
        // nonisolated deinit cannot reliably do for a main-actor property.
        openDeepLinkCancellable = NotificationCenter.default.publisher(for: .openDeepLink)
            .sink { [weak self] notification in
                // Logged synchronously rather than from a Task, so the event is not lost if the link
                // dismisses the chat and frees the model before a queued task would run. The sink is
                // main-actor isolated, so .openDeepLink must be posted on the main thread, as all
                // post sites do.
                guard let self,
                    let deepLinkUrl = notification.object as? URL,
                    DeepLink.getType(from: deepLinkUrl) == .helpCenter
                else { return }
                log.addUserAction(
                    type: .custom,
                    name: "Help center opened from the chat",
                    error: nil,
                    attributes: ["haveSentAMessage": messageVm.haveSentAMessage]
                )
            }

        NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)
            .sink { [weak self] _ in
                Task {
                    await self?.startFetchingNewMessages()
                }
            }
            .store(in: &applicationStateCancellable)

        NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)
            .sink { [weak self] _ in
                self?.pollTimerCancellable?.cancel()
            }
            .store(in: &applicationStateCancellable)
    }

    deinit {
        Task { @MainActor in
            NotificationCenter.default.post(name: .chatClosed, object: nil)
        }
    }

    @MainActor
    func startFetchingNewMessages() async {
        pollTimerCancellable = Timer.publish(every: 5, on: .main, in: .common)
            .autoconnect()
            .sink(receiveValue: { [weak self] _ in
                Task { @MainActor [weak self] in
                    await self?.messageVm.fetchMessages()
                }
            })
        await messageVm.fetchMessages()
    }
}

extension MessageStatus {
    /// `.failed` carries an error, so it can't be compared with `==`.
    fileprivate var isFailed: Bool {
        if case .failed = self { return true }
        return false
    }
}
