import Foundation
import Kingfisher
import YearInReviewCore
import hCore

@MainActor
@Observable
class StoriesScreenViewModel {
    let stories: [Story]
    private(set) var currentIndex = 0
    /// The story whose content is on screen. Stays on the previous story while a video story waits for its video's
    /// size, so the screen doesn't go blank or jump once the video lays out
    private(set) var shownIndex = 0
    /// Fills and animates the progress bars
    private let animator: StoryAnimator
    /// True while a finger is held on the story
    private var isHeld = false {
        didSet { animator.isPaused = isPaused }
    }
    /// True while the story's action URL is being opened
    private var isPausedForAction = false {
        didSet { animator.isPaused = isPaused }
    }
    /// Freezes progress, GIFs and videos
    var isPaused: Bool {
        isHeld || isPausedForAction
    }
    /// Where the shown story's action button was last laid out, in global coordinates. Only counts while the shown
    /// story has an action, so it is never reset
    @ObservationIgnored var actionButtonFrame: CGRect = .zero
    /// Fills the shown story's progress bar and then moves on. Cancelled when a switch starts, and started again
    /// once the next story is shown, so a video story's time only counts once it is visible
    @ObservationIgnored private var playback: Task<Void, Never>?
    /// Shows a video story anyway if its video never reports its size
    @ObservationIgnored private var videoSizeTimeout: Task<Void, Never>?
    /// True while the screen is on screen; playback only runs meanwhile
    @ObservationIgnored private var isActive = false

    @ObservationIgnored private var touchStartTime: Date?

    init(stories: [Story]) {
        self.stories = stories
        self.animator = StoryAnimator(storyCount: stories.count)
        ImagePrefetcher(urls: stories.compactMap(\.media?.prefetchableUrl), options: [.targetCache(ImageCache.default)])
            .start()
    }

    var currentStory: Story {
        stories[currentIndex]
    }

    var shownStory: Story {
        stories[shownIndex]
    }

    /// The stories laid out on screen: the shown one, and the current one while it waits hidden for its video's size
    var laidOutIndices: [Int] {
        shownIndex == currentIndex ? [currentIndex] : [shownIndex, currentIndex]
    }

    /// Called once a video story's video has its first frame, or the wait for it has timed out; shows it if it is
    /// still current and waiting
    func mediaSized(forStoryAt index: Int) {
        guard index == currentIndex, index != shownIndex else { return }
        show(storyAt: index)
    }

    /// How full each story's progress bar is, from 0 to 1
    var barProgress: [Double] {
        animator.barProgress
    }

    /// Whether a touch landed on the action button, which must not count as a tap or hold on the story
    func isOnActionButton(_ point: CGPoint) -> Bool {
        shownStory.action != nil && actionButtonFrame.contains(point)
    }

    // MARK: Playback

    /// Called when the screen appears
    func startPlaying() {
        isActive = true
        playShownStory()
    }

    /// Called when the screen goes away
    func stopPlaying() {
        isActive = false
        playback?.cancel()
        playback = nil
        videoSizeTimeout?.cancel()
        videoSizeTimeout = nil
    }

    /// Fills the shown story's progress bar, then moves on to the next story. Captures only the animator, so the
    /// view model is not kept alive by it
    private func playShownStory() {
        playback?.cancel()
        guard isActive else { return }
        let index = shownIndex
        playback = Task { [weak self, animator] in
            do {
                try await animator.play(storyAt: index)
            } catch {
                return  // Cancelled
            }
            guard !Task.isCancelled, let self else { return }
            playback = nil
            await goToStory(at: index + 1)
        }
    }

    /// Switches only once the progress bars have animated. Does nothing past either end, or while
    /// already switching. A video story stays hidden until its video can be shown.
    private func goToStory(at index: Int) async {
        guard stories.indices.contains(index), !animator.isSwitching else { return }
        playback?.cancel()
        playback = nil
        videoSizeTimeout?.cancel()
        videoSizeTimeout = nil
        await animator.animateSwitch(from: currentIndex, to: index)
        currentIndex = index
        guard case .video = stories[index].media, index != shownIndex else {
            show(storyAt: index)
            return
        }
        videoSizeTimeout = Task { [weak self] in
            try? await Task.sleep(for: .seconds(StoryConstants.videoSizeTimeout))
            guard !Task.isCancelled else { return }
            self?.mediaSized(forStoryAt: index)
        }
    }

    private func show(storyAt index: Int) {
        videoSizeTimeout?.cancel()
        videoSizeTimeout = nil
        shownIndex = index
        playShownStory()
    }

    // MARK: Action

    /// Pauses the story while the action's URL is opened; `URLOpener` adds an authorization code when the URL
    /// requires one
    func open(_ action: StoryAction) async {
        isPausedForAction = true
        await Dependencies.urlOpener.open(action.url)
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
        if forward, index == stories.count, !animator.isSwitching {
            animator.finish(storyAt: currentIndex)
            return
        }
        Task { await goToStory(at: index) }
    }
}
