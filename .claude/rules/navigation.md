---
paths:
  - "Projects/*/Sources/{Views,Screens,View,Viewables,Navigation,Components}/**/*.swift"
  - "Projects/*/Sources/*.swift"
  - "Projects/*/Sources/**/*Navigation*.swift"
  - "Projects/*/Sources/**/*Coordinator*.swift"
  - "Projects/hCoreUI/Sources/Router/**/*.swift"
---

# Navigation and presentation (hCoreUI `Router/`)

<!-- The API you need when editing an existing flow. Building a new flow end to end: the `new-flow` skill. -->

## Stack and routes

- `hNavigationStack(router:options:tracking:) { Root().routerDestination(for: Route.self) { route in … } }`
- `RouterOptions`: `.navigationBarHidden`, `.largeNavigationBar`, `.ignoreNavigationBarVisibility`,
  `.extendedNavigationWidth`, `.navigationType(type: .large)`
- `.routerDestination(for:options:)` options: `.hidesBackButton`, `.hidesBottomBarWhenPushed`
- Routes are `Hashable & TrackingViewNameProtocol` (`push` won't accept anything else). See Tracking below.
- Child screens get the router with `@Environment(NavigationRouter.self)`; it's injected by `hNavigationStack`.

## NavigationRouter

| Call | Does |
|------|------|
| `push(route)` | Push a route |
| `pop()` | Remove the last route. `pop(Route.self)` / `pop(view)` do the same — they don't pop *to* a route |
| `popToRoot()` | Clear the path |
| `dismiss()` | Dismiss the whole presented flow this router belongs to |
| `dismiss(withDismissingAll: true)` | First dismiss everything presented on top of the flow, then the flow |

## Presenting

- Bottom sheet: `.detent(presented:)` / `.detent(item:)`, with `presentationStyle:` defaulting to
  `.detent(style: [.height])` (fits content). `[.large]` for full-height sheets, `.center` for a centered modal.
  `options:` `.alwaysOpenOnTop` (present from the top view controller), `.withoutGrabber`, `.disableDismissOnScroll`.
- Full screen: `.modally(presented:)` / `.modally(item:)`, same `options:`, plus `tracking:`.
- A presented root that needs a nav bar but no stack of its own: `.withDismissButton()` **then**
  `.embededInNavigation(options:tracking:)` — the other order puts the button outside the bar.
- `item:` payloads must be `Identifiable & Equatable`; wrap other data in a small struct rather than reading a store
  from the presented screen.
- A text field inside a sheet: add `.releasesKeyboardRetentionOnDeinit()` to that screen (iOS 26 retention, see the
  root `CLAUDE.md`).

## Tracking

Tracking names become Datadog RUM view names (`RUMViewTracker`, wired in App's `AppDelegate+Tracking.swift`): a view
starts on appear and stops on disappear. Where they come from:

- `hNavigationStack(tracking:)` / `.embededInNavigation(tracking:)` — the root screen
- each route's `nameForTracking` — pushed screens
- `.modally(tracking:)` — falls back to the content's type name when omitted
- `.detent` has **no** `tracking:` parameter and its content isn't tracked on its own. A sheet shows up in RUM only if
  its content is wrapped in `.embededInNavigation(tracking:)` or an `hNavigationStack`.

Rules:
- Build names from the type: `.init(describing: SomeScreen.self)` / `String(describing: SomeScreen.self)`. Never
  `String(describing: self)` on a view: that prints the instance with its stored properties — unstable names, and
  member data sent to Datadog. A view that conforms to `TrackingViewNameProtocol` itself uses
  `String(describing: Self.self)`.
- Names containing `Navigation` or `AnyView`, and empty names, are dropped silently (`getTrackingViewName()` in
  `NavigationRouter.swift`, `getViewName()` in `hHostingController.swift`). Name the screen, not its navigation
  wrapper; return `""` only to skip tracking on purpose.

## Embedding a flow

A flow that can run inside another flow's stack takes `router: NavigationRouter?` and creates its own
`hNavigationStack` only when it's `nil` (see `ChangeTierNavigation`). Never nest two stacks.
