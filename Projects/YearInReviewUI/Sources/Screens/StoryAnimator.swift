import SwiftUI

@MainActor
@Observable
final class StoryAnimator {
    /// How full each story's progress bar is, from 0 to 1
    private(set) var barProgress: [Double]
    /// While true the progress bar stands still, and the time does not count towards the story
    @ObservationIgnored var isPaused = false
    /// True while the bars animate towards another story; holds playback like a pause meanwhile
    @ObservationIgnored private(set) var isSwitching = false

    init(storyCount: Int) {
        barProgress = Array(repeating: 0, count: storyCount)
    }

    // MARK: Playing a story

    /// Fills the story's progress bar; returns once the bar is full. Throws when the task running it is cancelled
    func play(storyAt index: Int) async throws {
        try await fillProgress(at: index)
    }

    /// Fills the story's progress bar right away. The progress ticks still to come then find it full and change
    /// nothing
    func finish(storyAt index: Int) {
        withAnimation(.easeInOut(duration: StoryConstants.barTransitionDuration)) {
            barProgress[index] = 1
        }
    }

    private func fillProgress(at index: Int) async throws {
        let increment = StoryConstants.tickInterval / StoryConstants.storyDuration
        while barProgress[index] < 1 {
            try await sleep(for: StoryConstants.tickInterval)
            try Task.checkCancellation()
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

    /// Animates the bars one at a time: going forward the current bar fills up, going back the current bar
    /// empties and then the target one does, so that story starts over. Callers check `isSwitching` first; a
    /// second switch during one is ignored.
    func animateSwitch(from currentIndex: Int, to index: Int) async {
        guard !isSwitching else { return }
        isSwitching = true
        defer { isSwitching = false }

        let isGoingForward = index > currentIndex
        await animateBar(at: currentIndex, to: isGoingForward ? 1 : 0)
        if !isGoingForward {
            await animateBar(at: index, to: 0)
        }
    }

    private func animateBar(at index: Int, to value: Double) async {
        guard barProgress[index] != value else { return }
        withAnimation(.easeInOut(duration: StoryConstants.barTransitionDuration)) {
            barProgress[index] = value
        }
        try? await Task.sleep(for: .seconds(StoryConstants.barTransitionDuration))
    }
}
