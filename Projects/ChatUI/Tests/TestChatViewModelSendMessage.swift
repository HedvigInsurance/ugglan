import ChatCore
import Foundation
import TestDependencies
import Testing
import hCore

@testable import ChatUI

extension ChatDependencySuite {
    @MainActor
    final class TestChatViewModelSendMessage {
        private weak var sut: MockConversationService?
        // Test bodies are scoped in a do block so their locals are released before this check.
        private func expectServiceReleased() async {
            await delay(0.00001)

            #expect(sut == nil, "the mock service must not outlive the test that created it")
        }

        @Test
        func sendNewMessageSuccess() async {
            do {
                let messageType = MessageType.text(text: "test", action: nil)
                let mockService = MockData.createMockChatService(
                    sendMessage: { message in message }
                )
                let model = ChatScreenViewModel(chatService: mockService)
                await model.messageVm.send(message: .init(type: messageType))
                #expect(model.messageVm.messages.count == 1)
                #expect(model.messageVm.messages.first?.type == messageType)
                #expect(model.messageVm.messages.first?.status == .sent)
                #expect(mockService.events.count == 1)
                #expect(mockService.events.first == .sendMessage)
                sut = mockService
            }

            await expectServiceReleased()
        }

        @Test
        func sendNewMessageFailure() async {
            do {
                let messageType = MessageType.text(text: "test", action: nil)
                let mockService = MockData.createMockChatService(
                    sendMessage: { _ in throw ChatError.sendMessageFailed }
                )
                let model = ChatScreenViewModel(chatService: mockService)
                await model.messageVm.send(message: .init(type: messageType))
                #expect(model.messageVm.messages.count == 1)
                #expect(
                    model.messageVm.messages.first?.status
                        == Message(type: messageType).asFailed(with: ChatError.sendMessageFailed.localizedDescription)
                        .status
                )
                #expect(mockService.events.count == 1)
                #expect(mockService.events.first == .sendMessage)
                sut = mockService
            }

            await expectServiceReleased()
        }

        /// A poll that started before the send can return the sent message before the send response does.
        @Test
        func sentMessageReturnedByAPollInFlightIsNotDuplicated() async {
            do {
                let remoteMessage = Message(id: "remote", type: .text(text: "test", action: nil), date: Date())
                let gate = Gate()
                let mockService = MockData.createMockChatService(
                    fetchNewMessages: {
                        await gate.waitForPoll()
                        // Its own conversation, so failed messages other tests left in the shared store aren't added.
                        return .init(conversationId: "pollInFlight", with: [remoteMessage])
                    },
                    sendMessage: { _ in
                        await gate.waitForSend()
                        return remoteMessage
                    }
                )
                let model = ChatScreenViewModel(chatService: mockService)

                let poll = Task { await model.messageVm.fetchMessages() }
                await waitUntil(description: "the poll is in flight") { mockService.events.contains(.getNewMessages) }
                let send = Task { await model.messageVm.send(message: .init(type: .text(text: "test", action: nil))) }
                await waitUntil(description: "the send is in flight") { mockService.events.contains(.sendMessage) }

                gate.isPollReleased = true
                await poll.value
                gate.isSendReleased = true
                await send.value

                #expect(model.messageVm.messages.map(\.id) == [remoteMessage.id])
                sut = mockService
            }

            await expectServiceReleased()
        }
    }
}

@MainActor
private final class Gate {
    var isPollReleased = false
    var isSendReleased = false

    func waitForPoll() async {
        while !isPollReleased {
            await Task.yield()
        }
    }

    func waitForSend() async {
        while !isSendReleased {
            await Task.yield()
        }
    }
}
