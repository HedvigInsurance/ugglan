# HomeCore

UI-free data layer for Home: `HomeStore`, the member/contract/quick-action/FAQ/important-message/ongoing-quote and
puppy-guide models, the `HomeClient` and `PuppyGuideClient` protocols and their demo clients. No hCoreUI; the FAQ
models' tracking names, `HomeQuickAction` and `homeQuickActions` live in HomeUI.

## Key Files
- `Sources/HomeStore.swift` — `@MainActor @PersistableStore @Observable final class HomeStore: AppStore`, plus
  `MemberInfo` and `FutureStatus`. Fetches: `fetchHomeData()` (member state, important messages and quick actions in
  one request), `fetchMemberState()`, `fetchImportantMessages()`, `fetchQuickActions()`, `fetchOngoingQuotes()`,
  `fetchFAQ()`, `fetchChatNotifications()`, `fetchPuppyGuideIfNeeded()`. Keeps `toolbarOptionTypes` current from
  `CrossSellStore.hasNewOffer`, `quickActions.hasFirstVet` and the chat flag, skipping unchanged writes.
  `markPuppyGuideStoryAsRead(id:)` / `ratePuppyGuideStory(id:rating:)` update optimistically, revert on failure and
  return the error (the caller shows it).
- `Sources/Models/QuickAction.swift` — `QuickAction` (the backend's quick actions; `sickAbroad` carries ClaimsCore's
  `Deflection`), `EditInsuranceActionsWrapper`, `FirstVetPartner`, `FirstVetPartnersWrapper`, collection helpers
- `Sources/Models/` — `HomeContract`, `ImportantMessage`, `MemberContractState`, `OngoingQuote`, `PuppyGuide`,
  `UpcomingRenewal`, `HelpCenterFAQModel` / `FaqTopic` / `FAQModel`, and `DismissedOngoingQuotesTracker`
  (UserDefaults-backed, outlives logout on purpose)
- `Sources/Service/Protocols/` — `HomeClient` (+ `HomeData`, `MemberState`, `MessageState`), `PuppyGuideClient`
  (+ `PuppyGuideError`)
- `Sources/Service/DemoImplementation/` — `HomeClientDemo`, `PuppyGuideClientDemo`
- Octopus implementations: `Projects/App/Sources/Service/OctopusClientsImplementation/HomeClientOctopus.swift` and
  `PuppyGuideClientOctopus.swift`

## Dependencies
- hCore, ClaimsCore (`Deflection`), CrossSellCore (`CrossSellStore`), AppStateContainer, Environment
- Depended on by: HomeUI, ProfileUI (`HomeStore` in My info), App (Octopus clients, DI, `HomeStore` in navigation)

## Tests
- Store, model and tracker tests in `HomeDependencySuite` (`.serialized`). `MockData.swift`,
  `MockFeatureFlagsClient.swift` and `MockPuppyGuideClient.swift` (with `PuppyGuide.mock` and `PuppyGuideTestError`)
  are also compiled into HomeUITests through `sharedTestSources`.

## Gotchas
- `HomeStore` snapshot properties decode one by one (see `CLAUDE-architecture.md`): a new non-Optional property, a
  changed type, or a persisted model that gained a required field resets only that property to its default until
  the next fetch, and the rest of the store is still restored. `toolbarOptionTypes` is persisted, which is why
  `ToolbarOptionType`'s declaration lives in hCore.
- Member state, important messages and quick actions come from one `Home` query; the single-purpose fetches send
  the same query and keep only their part.
