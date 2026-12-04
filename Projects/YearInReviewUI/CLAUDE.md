# YearInReviewUI

The Year in review stories screen, built on YearInReviewCore.

## Key Files
- `Sources/Screens/StoriesScreen.swift` — `StoriesScreen(stories:)`: the form, bottom-attached button, progress bar in
  the toolbar and the tap/hold gesture
- `Sources/Screens/StoriesScreenViewModel.swift` — `StoriesScreenViewModel`: which story plays, pause state,
  tap/hold handling and opening a story's action; drives the animator
- `Sources/Screens/StoryAnimator.swift` — `StoryAnimator`: the step-by-step reveal and fade-out, the progress bars
  and the paused-aware sleep that times them
- `Sources/StoryConstants.swift` — `StoryConstants`: durations, reveal and fade-out delays, media size caps
- `Sources/Views/StoryContentView.swift` — media, title and description; `HStack` in landscape, `StoryPortraitLayout`
  in portrait
- `Sources/Views/StoryPortraitLayout.swift` — `Layout` that gives the media the height the texts leave over, and the
  `StoryMediaRole` layout value marking the media
- `Sources/Views/StoryMediaView.swift` — gif/image/video media with the size cap for the size class, aspect-ratio
  sizing and GIF pause/resume
- `Sources/Views/StoryVideoPlayer.swift` — `UIViewRepresentable` around a muted `AVPlayer` that reports the video's size
- `Sources/Views/StoryButtonsView.swift` — the story's action button, hidden until revealed
- `Sources/Views/StoryProgressBar.swift` — one progress bar per story

## Dependencies
- hCore, hCoreUI, YearInReviewCore
- Depended on by: App (presents `StoriesScreen`)

## Gotchas
- `StoriesScreen` only plays the stories it is given; it has no loading or empty state. `YearInReviewStore` fetches
  them, and callers present the screen only when there is at least one story.
- The time a story is paused (held, or while its action URL opens) or switching does not count towards its duration:
  the view model's `sleep(for:)` only counts ticks while playing.
- Playback runs in the screen's `.task(id:)`, which cancels it whenever the story changes.
