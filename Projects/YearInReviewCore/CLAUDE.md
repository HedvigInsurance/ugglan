# YearInReviewCore

UI-free data layer for Year in review: the story models, the client protocol, the demo client and
`YearInReviewStore`, which fetches and persists the member's stories. No SwiftUI or hCoreUI.

## Key Files
- `Sources/Models/Story.swift` — `Story`, `StoryAction`, `StoryMedia` (the media kind comes from the file extension),
  `YearInReviewStories` (the `Identifiable` wrapper `modally(item:)` presents)
- `Sources/Models/YearInReviewChipState.swift` — `UserDefaults` key for whether the Home chip has been tapped
- `Sources/Service/Protocols/YearInReviewClient.swift` — `YearInReviewClient`
- `Sources/Service/DemoImplementation/YearInReviewClientDemo.swift` — demo client; its `stories` feed the previews
- `Sources/YearInReviewStore.swift` — `YearInReviewStore` (`@PersistableStore` `AppStore`), `fetchStories()`

## Dependencies
- hCore
- Depended on by: YearInReviewUI, Home (chip, navigation), Profile (dev settings toggle), App
  (`YearInReviewClientOctopus`, DI, deep link)

## Gotchas
- The stories are gated by the `showYearInReview` flag in the store, not in the views: `fetchStories()` empties them
  while the flag is off, and the store refetches whenever the flag changes, so an entry point only has to check
  that `stories` isn't empty.
- `fetchStories()` fetches once per session: it keeps the session's fetch as a `@Transient` `Task`, so a call while
  it is in flight (a deep link during Home's fetch) awaits it instead of seeing the stories empty, and later calls
  don't reload. The task is cleared when the fetch fails (the persisted stories are kept) or the flag turns off.
- The stories are localized by the backend, so the store drops them (persisted ones too) and fetches again when
  `Localization.Locale.currentLocale` changes; nothing else needs to react to a language change.
- `stories` is persisted so entry points can show on a cold start, which is why `Story` and its nested types are
  `Codable` and `Sendable`.
- The articles from the API have no id, so `YearInReviewClientOctopus` uses each one's position as `Story.id`.
