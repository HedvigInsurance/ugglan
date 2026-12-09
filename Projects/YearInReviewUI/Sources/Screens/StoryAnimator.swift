import SwiftUI

struct StoryReveal {
    var media = false
    var title = false
    var description = false
    var action = false
}

@MainActor
@Observable
final class StoryAnimator {
    private(set) var reveal = StoryReveal()
    /// How full each story's progress bar is, from 0 to 1
    private(set) var barProgress: [Double]
    /// While true the reveal and the progress bar stand still, and the time does not count towards the story
    @ObservationIgnored var isPaused = false
    /// True while the bars animate towards another story; holds playback like a pause meanwhile
    @ObservationIgnored private(set) var isSwitching = false

    init(storyCount: Int) {
        barProgress = Array(repeating: 0, count: storyCount)
    }

    // MARK: Playing a story

    /// Reveals the story's content while filling its progress bar; returns once the bar is full.
    /// Throws when the task running it is cancelled.
    func play(storyAt index: Int) async throws {
        async let revealing: Void = revealContent()
        async let progressing: Void = fillProgress(at: index)
        try await revealing
        try await progressing
    }

    private func revealContent() async throws {
        try await sleep(for: StoryConstants.Reveal.mediaDelay)
        withAnimation { reveal.media = true }

        try await sleep(for: StoryConstants.Reveal.titleDelay)
        withAnimation { reveal.title = true }

        try await sleep(for: StoryConstants.Reveal.descriptionDelay)
        withAnimation { reveal.description = true }

        try await sleep(for: StoryConstants.Reveal.actionDelay)
        withAnimation { reveal.action = true }
    }

    /// Shows all of the story's content at once and fills its progress bar, skipping the remaining delays. The
    /// reveal steps and progress ticks still to come then find everything done and change nothing
    func finish(storyAt index: Int) {
        withAnimation {
            reveal = StoryReveal(media: true, title: true, description: true, action: true)
        }
        withAnimation(.easeInOut(duration: StoryConstants.barTransitionDuration)) {
            barProgress[index] = 1
        }
    }

    private func fillProgress(at index: Int) async throws {
        let increment = StoryConstants.tickInterval / StoryConstants.storyDuration
        while barProgress[index] < 1 {
            try await sleep(for: StoryConstants.tickInterval)
            barProgress[index] = min(barProgress[index] + increment, 1)
        }
    }

    /// Like `Task.sleep`, but time spent paused or switching story does not count towards `duration`
    private func sleep(for duration: TimeInterval) async throws {
        var remaining = duration
        while remaining > 0 {
            let tick = min(StoryConstants.tickInterval, remaining)
            try await Task.sleep(for: .seconds(tick))
            if !isPaused && !isSwitching {
                remaining -= tick
            }
        }
    }

    // MARK: Switching story

    /// Fades the current content out while animating the bars one at a time: going forward the current bar fills
    /// up, going back the current bar empties and then the target one does, so that story starts over.
    /// Returns once the old content has fully faded out, so the caller can switch story with the new story's
    /// views starting hidden. Callers check `isSwitching` first; a second switch during one is ignored.
    func animateSwitch(from currentIndex: Int, to index: Int) async {
        guard !isSwitching else { return }
        isSwitching = true
        defer { isSwitching = false }

        async let hiding: Void = hideContent()

        let isGoingForward = index > currentIndex
        await animateBar(at: currentIndex, to: isGoingForward ? 1 : 0)
        if !isGoingForward {
            await animateBar(at: index, to: 0)
        }

        await hiding
    }

    /// Fades out the visible parts of the current story one after another, in the reverse order they appeared
    private func hideContent() async {
        let steps: [WritableKeyPath<StoryReveal, Bool>] = [\.action, \.description, \.title, \.media]
        for (offset, step) in steps.filter({ reveal[keyPath: $0] }).enumerated() {
            if offset > 0 {
                try? await Task.sleep(for: .seconds(StoryConstants.ContentFadeOut.stepDelay))
            }
            withAnimation(.easeOut(duration: StoryConstants.ContentFadeOut.duration)) {
                reveal[keyPath: step] = false
            }
        }
        try? await Task.sleep(for: .seconds(StoryConstants.ContentFadeOut.duration))
    }

    private func animateBar(at index: Int, to value: Double) async {
        guard barProgress[index] != value else { return }
        withAnimation(.easeInOut(duration: StoryConstants.barTransitionDuration)) {
            barProgress[index] = value
        }
        try? await Task.sleep(for: .seconds(StoryConstants.barTransitionDuration))
    }
}
