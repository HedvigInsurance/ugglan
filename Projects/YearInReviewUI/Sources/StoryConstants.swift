import SwiftUI
import hCoreUI

enum StoryConstants {
    static let storyDuration: TimeInterval = 10
    /// How often the progress bar advances and a paused sleep checks whether it may continue
    static let tickInterval: TimeInterval = 0.05
    /// Touches shorter than this are taps that switch story, longer ones are holds that only pause
    static let tapThreshold: TimeInterval = 0.2
    /// How long a progress bar takes to fill up or empty when switching story
    static let barTransitionDuration: TimeInterval = 0.15
    /// How long a video story's texts wait for the video's size before they are shown anyway
    static let videoSizeTimeout: TimeInterval = 2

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
