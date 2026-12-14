import Foundation
import Kingfisher
import YearInReviewCore
import hCore
import hCoreUI

@MainActor
@Observable
class YearInReviewScreenViewModel {
    let stories: [Story]
    private(set) var currentIndex = 0
    /// False only while the first story is a video whose size and first frame are still loading, so it isn't shown
    /// at a guessed size that jumps once the video lays out. Later video stories wait before the switch instead
    private(set) var isShowingContent: Bool
    /// The one player every video story plays in, and each video's size and first frame, loaded up front
    let videoPlayback: StoryVideoPlayback
    /// Fills and animates the progress bars
    let animator: StoryAnimator
    /// True while a finger is held on the story
    private var isHeld = false {
        didSet { updatePause() }
    }
    /// True while the story's action URL is being opened
    private var isPausedForAction = false {
        didSet { updatePause() }
    }
    /// True while another screen is presented over this one. `.modally` presents over full screen, so this screen
    /// never disappears meanwhile
    private var isCovered = false {
        didSet { updatePause() }
    }
    /// Freezes progress, GIFs and videos
    var isPaused: Bool {
        isHeld || isPausedForAction || isCovered
    }
    /// Where the current story's action button was last laid out, in global coordinates. Only counts while the
    /// current story has an action, so it is never reset
    @ObservationIgnored var actionButtonFrame: CGRect = .zero
    /// Fills the current story's progress bar and then moves on. Cancelled when a switch starts, and started again
    /// once the next story is shown
    @ObservationIgnored private var progress: Task<Void, Never>?
    /// Waits for the first story's video info before showing it
    @ObservationIgnored private var firstVideoWait: Task<Void, Never>?
    /// True from a switch's start until the next story is shown, including the wait for its video to load
    @ObservationIgnored private var isSwitchingStory = false
    /// True while the screen is on screen; playback only runs meanwhile
    @ObservationIgnored private var isActive = false
    /// Checks while playing whether the screen is still the one on top
    @ObservationIgnored private var coverCheck: Task<Void, Never>?
    private let isScreenOnTop: @MainActor () -> Bool

    @ObservationIgnored private var touchStartTime: Date?
    /// False while VoiceOver or Switch Control is on: a full progress bar then stays on its story until the member
    /// moves on
    @ObservationIgnored var advancesAutomatically = true {
        didSet {
            if advancesAutomatically, !oldValue { moveOnIfFinished() }
        }
    }

    init(
        stories: [Story],
        loadVideoInfo: @escaping StoryVideoPlayback.InfoLoader = StoryVideoPlayback.loadInfo,
        videoCache: StoryVideoCache? = .shared,
        isScreenOnTop: @escaping @MainActor () -> Bool = { VisibleScreenTracker.isVisible(YearInReviewScreen.self) }
    ) {
        self.stories = stories
        self.isScreenOnTop = isScreenOnTop
        self.animator = StoryAnimator(storyCount: stories.count)
        self.videoPlayback = StoryVideoPlayback(
            urls: stories.compactMap(\.media?.videoUrl),
            loadInfo: loadVideoInfo,
            cache: videoCache
        )
        isShowingContent = stories.first?.media?.videoUrl == nil
        ImagePrefetcher(urls: stories.compactMap(\.media?.prefetchableUrl), options: [.targetCache(ImageCache.default)])
            .start()
    }

    var currentStory: Story {
        stories[currentIndex]
    }

    /// How full each story's progress bar is, from 0 to 1
    var barProgress: [Double] {
        animator.barProgress
    }

    /// Whether a touch landed on the action button, which must not count as a tap or hold on the story
    func isOnActionButton(_ point: CGPoint) -> Bool {
        isShowingContent && currentStory.action != nil && actionButtonFrame.contains(point)
    }

    // MARK: Playback

    /// Called when the screen appears
    func startPlaying() {
        isActive = true
        startCoverCheck()
        guard !isShowingContent, let url = currentStory.media?.videoUrl else {
            showCurrentStory()
            return
        }
        firstVideoWait?.cancel()
        firstVideoWait = Task { [weak self, videoPlayback] in
            await videoPlayback.waitUntilLoaded(url)
            guard !Task.isCancelled, let self else { return }
            isShowingContent = true
            showCurrentStory()
        }
    }

    /// Called when the screen goes away
    func stopPlaying() {
        isActive = false
        coverCheck?.cancel()
        coverCheck = nil
        isCovered = false
        firstVideoWait?.cancel()
        firstVideoWait = nil
        progress?.cancel()
        progress = nil
        updatePause()
    }

    /// Puts the current story's video, if any, in the shared player and fills its progress bar
    private func showCurrentStory() {
        if let url = currentStory.media?.videoUrl {
            videoPlayback.play(url, loops: currentStory.loopMedia)
        } else {
            videoPlayback.stop()
        }
        updatePause()
        playCurrentStory()
    }

    /// Polled, as nothing tells the screen when something is presented over it or dismissed again
    private func startCoverCheck() {
        coverCheck?.cancel()
        coverCheck = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(StoryConstants.coverCheckInterval))
                guard !Task.isCancelled, let self else { return }
                let isCovered = !isScreenOnTop()
                if self.isCovered != isCovered {
                    self.isCovered = isCovered
                }
            }
        }
    }

    private func updatePause() {
        animator.isPaused = isPaused
        videoPlayback.setPaused(isPaused || !isActive || !isShowingContent)
    }

    /// Fills the current story's progress bar, then moves on to the next story. Captures only the animator, so the
    /// view model is not kept alive by it
    private func playCurrentStory() {
        progress?.cancel()
        guard isActive, isShowingContent else { return }
        let index = currentIndex
        progress = Task { [weak self, animator] in
            do {
                try await animator.play(storyAt: index)
            } catch {
                return  // Cancelled
            }
            guard !Task.isCancelled, let self else { return }
            progress = nil
            guard advancesAutomatically else { return }
            await goToStory(at: index + 1)
        }
    }

    /// For a story whose bar filled up while it wasn't allowed to move on
    private func moveOnIfFinished() {
        guard isActive, progress == nil, animator.barProgress[currentIndex] >= 1 else { return }
        Task { await goToStory(at: currentIndex + 1) }
    }

    /// Does nothing past either end, or while already switching. A video story is only switched to once its video's
    /// size and first frame are known (or the wait for them timed out), so it lays out at its final size and shows a
    /// frame at once; the current story stays on screen meanwhile
    private func goToStory(at index: Int) async {
        guard stories.indices.contains(index), !isSwitchingStory, !animator.isSwitching else { return }
        isSwitchingStory = true
        defer { isSwitchingStory = false }
        progress?.cancel()
        progress = nil
        firstVideoWait?.cancel()
        firstVideoWait = nil
        if let url = stories[index].media?.videoUrl {
            await videoPlayback.waitUntilLoaded(url)
        }
        await animator.animateSwitch(from: currentIndex, to: index)
        currentIndex = index
        isShowingContent = true
        showCurrentStory()
    }

    // MARK: Action

    /// Pauses the story while the action's URL is opened; `URLOpener` adds an authorization code when the URL
    /// requires one
    func open(_ action: StoryAction) async {
        isPausedForAction = true
        await Dependencies.urlOpener.openWithoutMasking(action.url)
        isPausedForAction = false
    }

    // MARK: Touch handling

    func touchBegan() {
        guard touchStartTime == nil else { return }
        touchStartTime = Date()
        isHeld = true
    }

    /// A quick tap switches story, a hold only pauses until the finger lifts.
    /// While an action is being opened a touch only resumes the story.
    func touchEnded(isOnLeadingHalf: Bool) {
        let wasPausedForAction = isPausedForAction
        defer {
            touchStartTime = nil
            isHeld = false
            isPausedForAction = false
        }
        guard !wasPausedForAction, let touchStartTime,
            Date().timeIntervalSince(touchStartTime) < StoryConstants.tapThreshold
        else {
            return
        }
        goToAdjacentStory(forward: !isOnLeadingHalf)
    }

    /// Used by a tap and by VoiceOver's adjustable action, which stands in for tapping either half.
    /// Going forward from the last story fills its progress bar right away instead.
    func goToAdjacentStory(forward: Bool) {
        let index = forward ? currentIndex + 1 : currentIndex - 1
        if forward, index == stories.count, !isSwitchingStory, !animator.isSwitching {
            animator.finish(storyAt: currentIndex)
            return
        }
        Task { await goToStory(at: index) }
    }
}
