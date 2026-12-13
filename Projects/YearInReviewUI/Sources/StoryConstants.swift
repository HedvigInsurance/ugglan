import SwiftUI
import hCoreUI

enum StoryConstants {
    static let storyDuration: TimeInterval = 10
    /// How often the progress bar advances and a paused sleep checks whether it may continue
    static let tickInterval: TimeInterval = 0.05
    /// How often a playing story checks whether another screen covers it
    static let coverCheckInterval: TimeInterval = 0.25
    /// Touches shorter than this are taps that switch story, longer ones are holds that only pause
    static let tapThreshold: TimeInterval = 0.2
    /// How long a progress bar takes to fill up or empty when switching story
    static let barTransitionDuration: TimeInterval = 0.15
    /// How long a video story waits for its video's size and first frame before it is shown anyway
    static let videoLoadTimeout: TimeInterval = 2
    /// The longest side of a video's first frame, kept to about screen resolution
    static let posterMaxDimension: CGFloat = 1440
    /// How much of a video the player buffers ahead; small, so its first frame shows sooner
    static let videoForwardBufferDuration: TimeInterval = 1

    /// Upper bounds for a story's media when it sits next to the texts. iPhone in portrait has none: the media
    /// takes the full screen width inside `.padding16` on each side
    enum MediaSize {
        /// Landscape: the media sits next to the text, so it shares the width with it
        static let compactHeightMaxWidth: CGFloat = 250
        static let compactHeightMaxHeight: CGFloat = 250
        /// iPad: also next to the text, with more room to grow
        static let regularMaxWidth: CGFloat = 450
        static let regularMaxHeight: CGFloat = 450
    }
}
