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

    /// Delays between the steps that reveal a story's content, top to bottom
    enum Reveal {
        /// Short, so a newly switched-to story doesn't sit blank
        static let mediaDelay: TimeInterval = 0.2
        /// After the media
        static let titleDelay: TimeInterval = 0.6
        /// After the title
        static let descriptionDelay: TimeInterval = 0.8
        /// After the description, so it has been read a bit before the action shows up
        static let actionDelay: TimeInterval = 1
    }

    /// Before switching story, the content fades out step by step in the reverse order it was revealed
    enum ContentFadeOut {
        /// How long each step takes to fade out
        static let duration: TimeInterval = 0.15
        /// Delay between one step starting to fade out and the next one
        static let stepDelay: TimeInterval = 0.05
    }

    /// What `hForm` adds below its bottom-attached view, which the portrait content has to leave room for too
    static let formBottomPadding: CGFloat = .padding16

    /// The least the media keeps from the screen's sides in portrait, where it ignores the section padding
    static let portraitHorizontalPadding: CGFloat = .padding16

    /// Upper bounds for a story's media, so it doesn't grow huge on larger screens. iPhone in portrait has none:
    /// the media takes the full screen width inside `portraitHorizontalPadding`, and the height the texts leave over
    enum MediaSize {
        /// iPad: kept to a readable size instead of stretching over the whole screen
        static let regularMaxWidth: CGFloat = 1000
        static let regularMaxHeight: CGFloat = 1000
        /// Landscape: the media sits next to the text, so it shares the width with it
        static let compactHeightMaxWidth: CGFloat = 250
        static let compactHeightMaxHeight: CGFloat = 250
    }
}
