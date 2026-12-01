# YearInReviewUI

The Year in review stories screen, built on YearInReviewCore.

## Key Files
- `Sources/Screens/StoriesScreen.swift` — `StoriesScreen(stories:)`, the story content and media views, `StoryConstants`
  (durations, reveal delays, media sizes)
- `Sources/Screens/StoriesScreenViewModel.swift` — `StoriesScreenViewModel`: playback, progress bars, step-by-step
  reveal and fade-out, tap/hold handling and opening a story's action

## Dependencies
- hCore, hCoreUI, YearInReviewCore
- Depended on by: App (presents `StoriesScreen`)

## Gotchas
- `StoriesScreen` only plays the stories it is given; it has no loading or empty state. `YearInReviewStore` fetches
  them, and callers present the screen only when there is at least one story.
- The time a story is paused (held, or while its action URL opens) or switching does not count towards its duration:
  the view model's `sleep(for:)` only counts ticks while playing.
- Playback runs in the screen's `.task(id:)`, which cancels it whenever the story changes.
