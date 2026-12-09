import Foundation
import Kingfisher
import YearInReviewCore
import hCore

@MainActor
@Observable
class StoriesScreenViewModel {
    let stories: [Story]
    private(set) var currentIndex = 0
    /// Animates the content reveal, fade-out and the progress bars
    private let animator: StoryAnimator
    /// True while a finger is held on the story
    private var isHeld = false {
        didSet { animator.isPaused = isPaused }
    }
    /// True while the story's action URL is being opened
    private var isPausedForAction = false {
        didSet { animator.isPaused = isPaused }
    }
    /// Freezes progress, content reveal, GIFs and videos
    var isPaused: Bool {
        isHeld || isPausedForAction
    }
    /// Where the current story's action button is, in global coordinates; `.zero` when there is none
    @ObservationIgnored var actionButtonFrame: CGRect = .zero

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

    /// Which parts of the current story are visible
    var reveal: StoryReveal {
        animator.reveal
    }

    /// How full each story's progress bar is, from 0 to 1
    var barProgress: [Double] {
        animator.barProgress
    }

    /// Whether a touch landed on the visible action button, which must not count as a tap or hold on the story
    func isOnActionButton(_ point: CGPoint) -> Bool {
        reveal.action && actionButtonFrame.contains(point)
    }

    // MARK: Playback

    /// Reveals the current story's content while filling its progress bar, then moves on to the next story.
    /// Runs in the screen's `.task(id:)`, which cancels it whenever the story changes.
    func playCurrentStory() async {
        do {
            try await animator.play(storyAt: currentIndex)
        } catch {
            return  // Cancelled
        }
        await goToStory(at: currentIndex + 1)
    }

    /// Switches only once the current story has animated out. Does nothing past either end, or while
    /// already switching.
    private func goToStory(at index: Int) async {
        guard stories.indices.contains(index), !animator.isSwitching else { return }
        actionButtonFrame = .zero
        await animator.animateSwitch(from: currentIndex, to: index)
        currentIndex = index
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
    /// Going forward from the last story shows all of its content and fills its progress bar right away instead.
    func goToAdjacentStory(forward: Bool) {
        let index = forward ? currentIndex + 1 : currentIndex - 1
        if forward, index == stories.count, !animator.isSwitching {
            animator.finish(storyAt: currentIndex)
            return
        }
        Task { await goToStory(at: index) }
    }
}
