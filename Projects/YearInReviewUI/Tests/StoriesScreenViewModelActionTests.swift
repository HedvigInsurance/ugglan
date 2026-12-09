import Foundation
import TestDependencies
import Testing
import YearInReviewCore
import hCore

@testable import YearInReviewUI

extension YearInReviewUIDependencySuite {
    /// Nested in `YearInReviewUIDependencySuite` because `open(_:)` resolves `URLOpener` from `Dependencies.shared`.
    @MainActor
    final class StoriesScreenViewModelActionTests {
        private weak var vm: StoriesScreenViewModel?
        private weak var opener: MockURLOpener?

        private func makeViewModel(storyCount: Int = 2) throws -> StoriesScreenViewModel {
            let action = StoryAction(title: "Open", url: try #require(URL(string: "https://hedvig.com/action")))
            let stories = (0..<storyCount)
                .map { Story(id: "\($0)", title: "title \($0)", description: "text", fileUrl: nil, action: action) }
            let viewModel = StoriesScreenViewModel(stories: stories)
            vm = viewModel
            return viewModel
        }

        /// The opener stays suspended in `open` until `finishOpening()`, so the paused state can be observed
        private func makeSuspendingOpener() -> MockURLOpener {
            let mockOpener = MockData.createMockURLOpener()
            mockOpener.suspendsOpening = true
            opener = mockOpener
            return mockOpener
        }

        /// Longer than the tap's bar animation, so a story switch would have finished by then
        private func waitPastStorySwitch() async {
            await delay(StoryConstants.barTransitionDuration * 3)
        }

        private func expectReleased() async {
            Dependencies.shared.remove(for: URLOpener.self)
            // A tap starts an unstructured Task holding the view model until the bar animation ends.
            await waitUntil(description: "the view model is released after the test") { self.vm == nil }
            #expect(opener == nil, "the mock opener must not outlive its dependency registration")
        }

        @Test
        func openPausesUntilTheUrlIsOpened() async {
            await recordingErrors {
                let mockOpener = makeSuspendingOpener()
                let viewModel = try makeViewModel()
                let action = try #require(viewModel.currentStory.action)

                #expect(!viewModel.isPaused)
                let opening = Task { await viewModel.open(action) }
                await waitUntil(description: "the action URL is being opened") { !mockOpener.openedURLs.isEmpty }

                #expect(viewModel.isPaused)
                #expect(mockOpener.openedURLs == [action.url])

                mockOpener.finishOpening()
                await opening.value
                #expect(!viewModel.isPaused)
            }

            await expectReleased()
        }

        @Test
        func quickTapWhileOpeningResumesWithoutSwitchingStory() async {
            await recordingErrors {
                let mockOpener = makeSuspendingOpener()
                let viewModel = try makeViewModel()
                let action = try #require(viewModel.currentStory.action)

                let opening = Task { await viewModel.open(action) }
                await waitUntil(description: "the action URL is being opened") { !mockOpener.openedURLs.isEmpty }
                viewModel.touchBegan()
                viewModel.touchEnded(isOnLeadingHalf: false)

                #expect(!viewModel.isPaused)
                await waitPastStorySwitch()
                #expect(viewModel.currentIndex == 0)
                #expect(viewModel.barProgress == [0, 0], "no bar animation towards the next story should start")

                mockOpener.finishOpening()
                await opening.value
            }

            await expectReleased()
        }

        @Test
        func quickTapWithoutOpenSwitchesToNextStory() async {
            await recordingErrors {
                let viewModel = try makeViewModel()

                viewModel.touchBegan()
                #expect(viewModel.isPaused)
                viewModel.touchEnded(isOnLeadingHalf: false)

                #expect(!viewModel.isPaused)
                await waitUntil(description: "the tap moves to the next story") { viewModel.currentIndex == 1 }
                #expect(viewModel.currentIndex == 1)
            }

            await expectReleased()
        }

        @Test
        func tapDuringPlaybackMovesOnlyOneStory() async {
            await recordingErrors {
                let viewModel = try makeViewModel(storyCount: 3)
                viewModel.startPlaying()
                await delay(StoryConstants.tickInterval * 2)

                viewModel.goToAdjacentStory(forward: true)
                await waitUntil(description: "moves to the next story") { viewModel.currentIndex == 1 }
                await waitPastStorySwitch()
                #expect(viewModel.currentIndex == 1, "the old playback must not move on by another story")
                #expect(viewModel.barProgress[2] == 0)

                viewModel.stopPlaying()
            }

            await expectReleased()
        }

        @Test
        func videoStoryShowsOnceItsVideoIsSized() async {
            await recordingErrors {
                let videoUrl = try #require(URL(string: "https://hedvig.com/story.mp4"))
                let stories = [
                    Story(id: "0", title: "text", description: "text", fileUrl: nil),
                    Story(id: "1", title: "video", description: "text", fileUrl: videoUrl),
                ]
                let viewModel = StoriesScreenViewModel(stories: stories)
                vm = viewModel

                viewModel.goToAdjacentStory(forward: true)
                await waitUntil(description: "moves to the video story") { viewModel.currentIndex == 1 }
                #expect(viewModel.shownIndex == 0, "the previous story stays until the video has its size")
                #expect(viewModel.laidOutIndices == [0, 1])

                viewModel.mediaSized(forStoryAt: 1)
                #expect(viewModel.shownIndex == 1)
                #expect(viewModel.laidOutIndices == [1])
            }

            await expectReleased()
        }

        @Test
        func videoStoryProgressOnlyStartsOnceShown() async {
            await recordingErrors {
                let viewModel = try makeVideoViewModel()
                viewModel.startPlaying()

                viewModel.goToAdjacentStory(forward: true)
                await waitUntil(description: "moves to the video story") { viewModel.currentIndex == 1 }
                await delay(StoryConstants.tickInterval * 4)
                #expect(viewModel.barProgress[1] == 0, "a hidden video story's time must not count")

                viewModel.mediaSized(forStoryAt: 1)
                await waitUntil(description: "the shown video story plays") { viewModel.barProgress[1] > 0 }

                viewModel.stopPlaying()
            }

            await expectReleased()
        }

        @Test
        func goingBackWhileAVideoStoryWaitsPlaysTheShownStoryAgain() async {
            await recordingErrors {
                let viewModel = try makeVideoViewModel()
                viewModel.startPlaying()

                viewModel.goToAdjacentStory(forward: true)
                await waitUntil(description: "moves to the video story") { viewModel.currentIndex == 1 }
                viewModel.goToAdjacentStory(forward: false)
                await waitUntil(description: "moves back") { viewModel.currentIndex == 0 }
                #expect(viewModel.shownIndex == 0)
                #expect(viewModel.laidOutIndices == [0])
                await waitUntil(description: "the first story plays again") { viewModel.barProgress[0] > 0 }

                viewModel.stopPlaying()
            }

            await expectReleased()
        }

        @Test
        func actionButtonOnlyCountsWhileTheShownStoryHasAnAction() async {
            await recordingErrors {
                let viewModel = try makeVideoViewModel()
                viewModel.actionButtonFrame = CGRect(x: 0, y: 0, width: 100, height: 50)
                #expect(!viewModel.isOnActionButton(CGPoint(x: 10, y: 10)), "the first story has no action")
            }

            await expectReleased()
        }

        /// A text story followed by a video story
        private func makeVideoViewModel() throws -> StoriesScreenViewModel {
            let videoUrl = try #require(URL(string: "https://hedvig.com/story.mp4"))
            let stories = [
                Story(id: "0", title: "text", description: "text", fileUrl: nil),
                Story(id: "1", title: "video", description: "text", fileUrl: videoUrl),
            ]
            let viewModel = StoriesScreenViewModel(stories: stories)
            vm = viewModel
            return viewModel
        }

        @Test
        func adjacentStoryMovesForwardAndBack() async {
            await recordingErrors {
                let viewModel = try makeViewModel()

                viewModel.goToAdjacentStory(forward: true)
                await waitUntil(description: "moves to the next story") { viewModel.currentIndex == 1 }
                #expect(viewModel.currentIndex == 1)

                viewModel.goToAdjacentStory(forward: true)
                await waitPastStorySwitch()
                #expect(viewModel.currentIndex == 1, "there is no story past the last one")
                #expect(viewModel.barProgress[1] == 1, "going forward from the last story fills its progress bar")

                viewModel.goToAdjacentStory(forward: false)
                await waitUntil(description: "moves back to the first story") { viewModel.currentIndex == 0 }
                #expect(viewModel.currentIndex == 0)
            }

            await expectReleased()
        }
    }
}
