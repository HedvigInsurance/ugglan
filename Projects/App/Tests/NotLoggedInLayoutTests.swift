import AuthenticationCore
import Combine
import Environment
import Foundation
@preconcurrency import HedvigShared
import KMPNativeCoroutinesAsync
import KMPNativeCoroutinesCore
import Logger
import SwiftUI
import TestDependencies
import Testing
import hCore
import hGraphQL

@testable import Ugglan

@MainActor
struct NotLoggedInLayoutTests {
    @Test
    func portraitAtANormalTextSizeNeedsTheWholeHeightOnlyWhenTheContentDoesNotFit() {
        #expect(
            !NotLoggedInView.needsTheWholeHeight(
                verticalSizeClass: .regular,
                dynamicTypeSize: .large,
                contentFitsTheBottomHalf: true
            )
        )
        #expect(
            NotLoggedInView.needsTheWholeHeight(
                verticalSizeClass: .regular,
                dynamicTypeSize: .large,
                contentFitsTheBottomHalf: false
            )
        )
    }

    @Test
    func landscapeAndAccessibilitySizesNeedTheWholeHeightEvenWhenTheContentFits() {
        #expect(
            NotLoggedInView.needsTheWholeHeight(
                verticalSizeClass: .compact,
                dynamicTypeSize: .large,
                contentFitsTheBottomHalf: true
            )
        )
        #expect(
            NotLoggedInView.needsTheWholeHeight(
                verticalSizeClass: .regular,
                dynamicTypeSize: .accessibility1,
                contentFitsTheBottomHalf: true
            )
        )
    }
}

/// Answers with the given responses in order, then with no messages.
@MainActor
private final class MockPublicImportantMessagesClient: PublicImportantMessagesClient {
    enum Event: Equatable {
        case getMessages
    }

    private var responses: [() async throws -> [PublicImportantMessage]]
    private(set) var events: [Event] = []

    init(responses: [() async throws -> [PublicImportantMessage]]) {
        self.responses = responses
    }

    func getMessages() async throws -> [PublicImportantMessage] {
        events.append(.getMessages)
        guard !responses.isEmpty else { return [] }
        return try await responses.removeFirst()()
    }
}

/// Holds an answer back until the test opens it.
@MainActor
private final class Gate {
    private var continuation: CheckedContinuation<Void, Never>?
    private var isOpen = false

    func wait() async {
        guard !isOpen else { return }
        await withCheckedContinuation { continuation = $0 }
    }

    func open() {
        isOpen = true
        continuation?.resume()
        continuation = nil
    }
}
