import Foundation
import TestDependencies
import Testing
import UIKit
import YearInReviewCore
import hCore

@testable import YearInReviewUI

extension YearInReviewUIDependencySuite {
    /// Nested in `YearInReviewUIDependencySuite` because `open(_:)` resolves `URLOpener` from `Dependencies.shared`.
    @MainActor
    final class YearInReviewScreenViewModelActionTests {
        private weak var vm: YearInReviewScreenViewModel?
        private weak var opener: MockURLOpener?

        /// The screen counts as on top unless `isScreenOnTop` says otherwise; no screen registers with
        /// `VisibleScreenTracker` in tests
        private func makeViewModel(
            storyCount: Int = 2,
            isScreenOnTop: @escaping @MainActor () -> Bool = { true }
        ) throws -> YearInReviewScreenViewModel {
            let action = StoryAction(title: "Open", url: try #require(URL(string: "https://hedvig.com/action")))
            let stories = (0..<storyCount)
                .map { Story(id: "\($0)", title: "title \($0)", description: "text", fileUrl: nil, action: action) }
            let viewModel = YearInReviewScreenViewModel(stories: stories, isScreenOnTop: isScreenOnTop)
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
        func aFullStoryWaitsWhileNotAdvancingAutomatically() async {
            await recordingErrors {
                let viewModel = try makeViewModel()
                viewModel.advancesAutomatically = false
                viewModel.startPlaying()
                await waitUntil(description: "the first story plays") { viewModel.barProgress[0] > 0 }

                viewModel.animator.finish(storyAt: 0)
                await waitPastStorySwitch()
                #expect(viewModel.currentIndex == 0, "a full story must not move on by itself")

                viewModel.advancesAutomatically = true
                await waitUntil(description: "moves on once allowed") { viewModel.currentIndex == 1 }

                viewModel.stopPlaying()
            }

            await expectReleased()
        }

        @Test
        func aScreenPresentedOnTopPausesUntilItIsDismissed() async {
            await recordingErrors {
                var isOnTop = true
                let viewModel = try makeViewModel(isScreenOnTop: { isOnTop })
                viewModel.startPlaying()
                await waitUntil(description: "the first story plays") { viewModel.barProgress[0] > 0 }

                isOnTop = false
                await waitUntil(description: "the covered story pauses") { viewModel.isPaused }
                let progress = viewModel.barProgress[0]
                await delay(StoryConstants.tickInterval * 4)
                #expect(viewModel.barProgress[0] == progress, "a covered story's time must not count")

                isOnTop = true
                await waitUntil(description: "the story resumes once uncovered") { !viewModel.isPaused }
                await waitUntil(description: "the story plays on") { viewModel.barProgress[0] > progress }

                viewModel.stopPlaying()
            }

            await expectReleased()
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
        func videoStoryIsSwitchedToOnceItsSizeIsLoaded() async {
            await recordingErrors {
                let gate = VideoInfoGate()
                let viewModel = try makeViewModel(media: [nil, "story.mp4"], gate: gate)

                viewModel.goToAdjacentStory(forward: true)
                await waitPastStorySwitch()
                #expect(
                    viewModel.currentIndex == 0,
                    "the current story stays until the video's size and first frame are known"
                )

                gate.release()
                await waitUntil(description: "moves to the video story") { viewModel.currentIndex == 1 }
                let url = try #require(viewModel.currentStory.media?.videoUrl)
                let info = try #require(viewModel.videoPlayback.infos[url])
                #expect(info.size == VideoInfoGate.size)
                #expect(info.poster != nil)
            }

            await expectReleased()
        }

        @Test
        func videoStoryIsSwitchedToWhenItsSizeNeverLoads() async {
            await recordingErrors {
                let gate = VideoInfoGate()
                let viewModel = try makeViewModel(media: [nil, "story.mp4"], gate: gate)

                viewModel.goToAdjacentStory(forward: true)
                await waitUntil(
                    description: "moves to the video story after the timeout",
                    timeout: StoryConstants.videoLoadTimeout + 2
                ) { viewModel.currentIndex == 1 }
                gate.release()
            }

            await expectReleased()
        }

        @Test
        func tapWhileWaitingForAVideoSizeIsIgnored() async {
            await recordingErrors {
                let gate = VideoInfoGate()
                let viewModel = try makeViewModel(media: [nil, "story.mp4", nil], gate: gate)

                viewModel.goToAdjacentStory(forward: true)
                await delay(StoryConstants.tickInterval)
                viewModel.goToAdjacentStory(forward: true)
                gate.release()
                await waitUntil(description: "moves to the video story") { viewModel.currentIndex == 1 }
                await waitPastStorySwitch()
                #expect(viewModel.currentIndex == 1, "the second tap must not move on by another story")
            }

            await expectReleased()
        }

        @Test
        func firstVideoStoryIsHiddenUntilItsSizeLoads() async {
            await recordingErrors {
                let gate = VideoInfoGate()
                let viewModel = try makeViewModel(media: ["story.mp4", nil], gate: gate)
                #expect(!viewModel.isShowingContent)
                viewModel.startPlaying()

                await delay(StoryConstants.tickInterval * 4)
                #expect(viewModel.barProgress[0] == 0, "a hidden story's time must not count")

                gate.release()
                await waitUntil(description: "the first story is shown") { viewModel.isShowingContent }
                await waitUntil(description: "the first story plays") { viewModel.barProgress[0] > 0 }

                viewModel.stopPlaying()
            }

            await expectReleased()
        }

        @Test
        func firstVideoStoryIsShownWhenItsSizeNeverLoads() async {
            await recordingErrors {
                let gate = VideoInfoGate()
                let viewModel = try makeViewModel(media: ["story.mp4", nil], gate: gate)
                viewModel.startPlaying()

                await waitUntil(
                    description: "the first story is shown after the timeout",
                    timeout: StoryConstants.videoLoadTimeout + 2
                ) { viewModel.isShowingContent }

                viewModel.stopPlaying()
                gate.release()
            }

            await expectReleased()
        }

        @Test
        func firstStoryWithoutVideoIsShownRightAway() async {
            await recordingErrors {
                let viewModel = try makeViewModel(media: [nil, "story.mp4"], gate: VideoInfoGate())
                #expect(viewModel.isShowingContent)
            }

            await expectReleased()
        }

        @Test
        func actionButtonOnlyCountsWhileTheCurrentStoryHasAnAction() async {
            await recordingErrors {
                let viewModel = try makeViewModel(media: [nil, "story.mp4"], gate: VideoInfoGate())
                viewModel.actionButtonFrame = CGRect(x: 0, y: 0, width: 100, height: 50)
                #expect(!viewModel.isOnActionButton(CGPoint(x: 10, y: 10)), "the first story has no action")
            }

            await expectReleased()
        }

        /// One story per entry, with a file of that name or none. The videos' sizes and first frames come from
        /// `gate`, and nothing is downloaded to the video cache
        private func makeViewModel(media: [String?], gate: VideoInfoGate) throws -> YearInReviewScreenViewModel {
            let stories = try media.enumerated()
                .map { index, file in
                    let url = try file.map { try #require(URL(string: "https://hedvig.com/\($0)")) }
                    return Story(id: "\(index)", title: "title \(index)", description: "text", fileUrl: url)
                }
            let viewModel = YearInReviewScreenViewModel(
                stories: stories,
                loadVideoInfo: gate.loader,
                videoCache: StoryVideoCache(
                    directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString),
                    download: { _ in throw URLError(.cancelled) }
                ),
                isScreenOnTop: { true }
            )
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

/// Hands out a video's size and first frame only once `release()` is called, so a test decides when they are known
private final class VideoInfoGate: Sendable {
    static let size = CGSize(width: 16, height: 9)
    private let released: AsyncStream<Void>
    private let continuation: AsyncStream<Void>.Continuation

    init() {
        (released, continuation) = AsyncStream.makeStream()
    }

    func release() {
        continuation.finish()
    }

    /// `size` and a blank image of that size; nothing when the load was cancelled
    var loader: StoryVideoPlayback.InfoLoader {
        { [released] _ in
            for await _ in released {
                // Only waits for the stream to finish; nothing is sent on it
            }
            guard !Task.isCancelled else { return StoryVideoInfo() }
            let poster = UIGraphicsImageRenderer(size: Self.size)
                .image { _ in
                    // Nothing drawn: a blank image is enough for a poster
                }
            return StoryVideoInfo(size: Self.size, poster: poster)
        }
    }
}
