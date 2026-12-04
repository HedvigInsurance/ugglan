import Foundation
import TestDependencies
import Testing
import hCore
import hCoreUI

@testable import Forever

extension ForeverDependencySuite {
    @MainActor
    final class ForeverCampaignMessagesTests {
        private weak var sut: MockForeverService?

        @Test
        func reloadExposesTheCampaignMessages() async {
            let messages: [ForeverCampaignMessage] = [
                .init(
                    id: "with-link",
                    message: "Double discount",
                    linkInfo: .init(url: URL(string: "https://www.hedvig.com")!, buttonText: "Read more")
                ),
                .init(id: "without-link", message: "Second message", linkInfo: nil),
            ]

            // Scoped so the mock service and view model are released before expectServiceReleased() runs.
            do {
                let mockService = MockData.createMockForeverService(fetchCampaignMessages: { messages })
                sut = mockService

                let vm = ForeverNavigationViewModel()
                await vm.reload()

                #expect(vm.campaignMessages == messages)
                #expect(vm.foreverData != nil)
                #expect(vm.viewState == .success)
                #expect(mockService.events.contains(.getCampaignMessages))
                #expect(mockService.events.contains(.getMemberReferralInformation))
            }

            await expectServiceReleased()
        }

        @Test
        func campaignMessagesFailureLeavesThemEmptyAndReferralDataLoaded() async {
            do {
                let mockService = MockData.createMockForeverService(
                    fetchCampaignMessages: { throw CampaignMessagesError.unavailable }
                )
                sut = mockService

                let vm = ForeverNavigationViewModel()
                vm.campaignMessages = [.init(id: "stale", message: "Stale", linkInfo: nil)]
                await vm.reload()

                #expect(vm.campaignMessages.isEmpty)
                #expect(vm.foreverData != nil)
                #expect(vm.viewState == .success)
            }

            await expectServiceReleased()
        }

        @Test
        func referralDataDoesNotWaitForTheCampaignMessages() async {
            do {
                let mockService = MockData.createMockForeverService(
                    fetchCampaignMessages: {
                        try await Task.sleep(for: .seconds(60))
                        return []
                    }
                )
                sut = mockService

                let vm = ForeverNavigationViewModel()
                let reload = Task { await vm.reload() }

                await waitUntil(description: "the referral data shows while the campaign messages still load") {
                    vm.viewState == .success
                }
                #expect(vm.foreverData != nil)
                #expect(vm.campaignMessages.isEmpty)

                reload.cancel()
                await reload.value
            }

            await expectServiceReleased()
        }

        // Not deinit: this has to suspend before it reads sut.
        private func expectServiceReleased() async {
            Dependencies.shared.remove(for: ForeverClient.self)
            await delay(0.0000001)
            #expect(sut == nil, "the mock service must not outlive its dependency registration")
        }
    }
}

private enum CampaignMessagesError: Error {
    case unavailable
}
