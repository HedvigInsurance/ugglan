# Ugglan — Hedvig iOS App

Tuist-managed iOS monorepo. Latest Swift, targeting iOS 17+.

## Build & Run

Generated Xcode projects (`project.xcproj`, JSON format, Xcode 27.2+) and SwiftGen output (`Derived/`) are
committed — a fresh clone opens and builds directly. Generated GraphQL code isn't committed: building the Ugglan,
Hedvig or Ugglan-Workspace scheme generates it in a pre-action from the committed schema. Tuist manifests remain the
source of truth: never hand-edit `project.xcproj`; change `Project.swift` / `Tuist/` and regenerate, then commit the
generated diff.

```bash
scripts/install-tuist.sh   # One-time: installs mise + tuist (mise is required by swiftgen.sh)
scripts/post-checkout.sh   # Regenerate everything (workspace, swiftgen, GraphQL codegen) — commit the result
scripts/generate.sh         # Regenerate Xcode workspace after module changes — commit the result
scripts/codegen.sh --update-schema  # Pull the latest dev GraphQL schema — commit schema.graphqls
```

- Use `scripts/generate.sh`, not a bare `tuist generate`: it also rewrites the schemes into the form Xcode saves
  (`scripts/normalize-schemes.py`), otherwise Xcode rewrites them on the next reload and leaves a diff.
- Don't commit a generation made in local-umbrella mode or with `TUIST_ENABLE_REVEAL=1`.
- `Package.resolved` isn't committed: Swift packages resolve from the version rules in the Tuist manifests, so
  builds can pick up newer versions within those rules.
- CI builds the committed files as is. `RunTestsArm64.yml` has a `Verify generated files` job for stale Tuist/SwiftGen
  output, but that workflow is disabled in Actions at the moment, so regenerate and check `git diff` locally.
- `ClaudeDocsCheck.yml` runs `scripts/check-claude-docs.py` on every PR; it fails if a CLAUDE.md, agent, rule
  or skill references a file or Swift symbol that no longer exists. When you rename or delete something, update the
  docs that mention it.
- GraphQL: `scripts/codegen.sh` generates `Projects/hGraphQL/Sources/Derived/GraphQL/` (gitignored) from
  `Projects/hGraphQL/GraphQL/schema.graphqls` and the `.graphql` files, and skips the work when none of them
  changed. The schemes run it as a pre-action; the hGraphQL target's "Check GraphQL code" phase fails the build
  if it's missing or stale (Xcode ignores pre-action failures — the log is `build/codegen/codegen.log`).

- **"Ugglan"** scheme for dev builds, **"Hedvig"** for production.
- Merge conflict in a generated `project.xcproj`, workspace or scheme: don't hand-merge it. Resolve the manifests
  (`Project.swift`, `Tuist/`), rerun `scripts/generate.sh` and commit its output.

## Verifying Changes

Inside Xcode, use the Xcode tools (`BuildProject`, `RunSomeTests`). They take the Xcode navigator path, not the disk
path: `Projects/<Module>/Sources/…` is `Projects/<Module>/Project/Sources/…`, and App is under
`Projects/Ugglan/…`. When one says "File not found in project structure", find the path with `XcodeGlob`
`**/<File>.swift`.

From a terminal, use a concrete simulator. Generic simulator destinations also build x86_64 and fail to link, because
the HedvigShared xcframework only has an arm64 simulator slice (otherwise pass `ARCHS=arm64 ONLY_ACTIVE_ARCH=YES`):

```bash
DEST='platform=iOS Simulator,name=iPhone 17e,OS=latest'
xcodebuild build -workspace Ugglan.xcworkspace -scheme Ugglan -destination "$DEST"
xcodebuild test -workspace Ugglan.xcworkspace -scheme Ugglan-Workspace -destination "$DEST" -only-testing:<Module>Tests
```

To check UI by hand, run the app in demo mode (no backend or login): on the login screen, long-press the BankID QR
area for 3 seconds. Demo mode uses the `*Demo` clients.

A task isn't done until the `Ugglan` scheme builds and the tests of every module you touched pass. If you couldn't
run them, say so. Before finishing, review `git diff` for missing `@MainActor`, tests that touch shared globals
outside their `<Module>DependencySuite`, and edits to generated files (`project.xcproj`, `Sources/Derived/`).

## Documentation

This file is the only CLAUDE.md. Step-by-step recipes with code (new service, flow or module) are skills in
`.claude/skills/`; test and view conventions are path-scoped rules in `.claude/rules/` that load with matching files.

## Project Layout

- Modules live in `Projects/<Module>/`. Feature modules are split into `<Name>Core` (UI-free: models, client
  protocol, service wrapper, demo client) and `<Name>UI` (views, navigation, ViewModels); smaller ones are a single
  module. Shared: hCore (utilities, DI), hCoreUI (design system, navigation), hGraphQL (Apollo client).
- Client protocols are in `Sources/Service/Protocols/`, demo clients in `Sources/Service/DemoImplementation/`, the real
  GraphQL clients in `Projects/App/Sources/Service/OctopusClientsImplementation/`, and `.graphql` files in
  `Projects/hGraphQL/GraphQL/Octopus/<Feature>/`.

## Architecture

### ViewModel Pattern (Primary)

`@MainActor @Observable` classes. Services injected with `@Inject`; state is plain stored properties. A view owns its
view model with `@State`, takes an injected one with `@Bindable` (or a plain `let` when it needs no bindings), and reads
a shared one with `@Environment(T.self)`.

Mark a stored property `@ObservationIgnored` when a view should not re-render for it — services, cancellables,
delegates and child view models. `@Observable` tracks every stored property, so anything that is not view state needs
saying so explicitly.

```swift
@MainActor
@Observable
public class SomeViewModel {
    @ObservationIgnored @Inject var someClient: SomeClientProtocol
    var items: [Item] = []
    var isLoading = false

    func fetchItems() async {
        isLoading = true
        do {
            items = try await someClient.getItems()
        } catch {
            // handle error
        }
        isLoading = false
    }
}
```

Navigation ViewModels hold both a router and navigation state, passed down with `@Bindable` or through `@Environment`.
Because `@Environment` has no projected value, a view that needs `$model.someProperty` off an injected model opens its
`body` with a local `@Bindable var model = model`.

Observation has no `combineLatest`, `removeDuplicates` or `debounce`, so when a chain needs them, bridge the property
instead of reimplementing the chain:

```swift
store.publisher(for: \.activeContracts)
    .combineLatest(featureFlags.publisher(for: \.data))
    .removeDuplicates()
    .sink { ... }
```

`publisher(for:)` replays the current value on subscribe, as `@Published` did, so an existing `dropFirst()` still means
what it meant.

#### Watching an observable from outside a view

SwiftUI tracks property reads inside `body` on its own. Anywhere else — a view model reacting to another view model
— use `publisher(for:)` from hCore and hold the `AnyCancellable`:

```swift
tabCancellable = publisher(for: \.selectedTab)
    .dropFirst()
    .sink { [weak self] _ in
        self?.updateBadge()
    }
```

`withObservationTracking` fires once and then stops, so the publisher re-arms it after every change. New values arrive
on the next main-actor turn, because observation reports a change *before* it is applied and the new value is not
readable yet. That also means it cannot catch a value that is set and cleared within one turn; something that transient
needs a hook in the setter itself.

### AppStore (Shared App-Wide State)

For state that needs to be shared across views and survive view lifecycles — typically modelling a feature domain
(claims, contracts, payments) rather than a single screen's state. Backed by the `AppStateContainer` module.

- Conform to `AppStore` (which inherits from `Observable`)
- Mark the class `@MainActor` and apply the `@PersistableStore` macro to opt into on-disk persistence
- State as plain stored properties; mark anything that should NOT be persisted with `@Transient` (errors, loading flags,
  etc.)

```swift
@MainActor
@PersistableStore
public final class SomeStore: AppStore {
    @Inject private var client: SomeClientProtocol

    public internal(set) var items: [Item] = []

    @Transient public private(set) var isFetching: Bool = false
    @Transient public private(set) var fetchError: String?

    public init() {}

    public func fetchItems() async {
        isFetching = true
        do {
            items = try await client.getItems()
            fetchError = nil
        } catch {
            fetchError = error.localizedDescription
        }
        isFetching = false
    }
}
```

Reading a store from a SwiftUI view: `@AppObservedObject var store: SomeStore` (holds it in `@State`, resolved from
`globalAppStateContainer`; `$store.property` gives a binding).

Reading a store from a ViewModel or non-View context: `@AppState private var store: SomeStore` (non-observing accessor)
or `let store: SomeStore = globalAppStateContainer.get()`.

Persistence is opt-in via `@PersistableStore`: the macro synthesises a `Snapshot` type from non-`@Transient` stored
properties and writes a debounced JSON blob to Application Support. Each snapshot property decodes on its own: when a
persisted value no longer decodes (a model gained a required field, a case was renamed), that property falls back to
the store's default and the rest of the snapshot is still restored, so persisted models need no custom `init(from:)`.
Call `globalAppStateContainer.clearPersistence()` to wipe (e.g. on logout) and `globalAppStateContainer.reset()` to drop
in-memory store instances.

### Navigation

All navigation goes through `hNavigationStack` + `NavigationRouter` (`hCoreUI/Sources/Router/`). The router is owned by
the flow's navigation ViewModel (or `@State` for simple flows); routes are `Hashable` enums conforming to
`TrackingViewNameProtocol`. Push with `router.push(...)`, present full screen with `.modally(...)` and bottom sheets
with `.detent(...)` — not SwiftUI `.sheet`, which can't do `.alwaysOpenOnTop`, the blurred backdrop or the `.center`
style (migrating was considered and rejected). `.sheet` is only used to host UIKit pickers and `SafariView`
(`FileSourcePickerView`, the important-messages views); the two feature screens still on it (`firstVetPartners` in
Home's `QuickActionsViewModel`, the new-offer sheet in `LoggedInNavigation`) are leftovers, not a pattern to copy.
Flows that can be embedded take an optional router and only create their own `hNavigationStack` when presented
standalone. API details: `.claude/rules/navigation.md`; a new flow end to end: the `new-flow` skill.

### Service Layer

Every client is a `@MainActor` protocol in the feature module (`Service/Protocols/`) with a demo implementation
(`Service/DemoImplementation/`) and an Octopus implementation in App
(`Projects/App/Sources/Service/OctopusClientsImplementation/`). See the `add-service` skill for the full recipe.

Feature service wrappers under `Service/` in the Core module (e.g. `ProfileService`, `hClaimFileUploadService`) are
logging facades over the injected client, not the GraphQL clients.

### Dependency Injection

Uses `@Inject` property wrapper (from `hCore`) and `Dependencies.shared`.

```swift
@Inject var client: SomeClientProtocol                                           // Usage
Dependencies.shared.add(module: Module { () -> SomeClientProtocol in Impl() })   // Register
Dependencies.shared.remove(for: SomeClientProtocol.self)                         // Teardown
```

### GraphQL

Apollo iOS client. `.graphql` files live in `Projects/hGraphQL/GraphQL/Octopus/<Feature>/`. Generated types in
`Projects/hGraphQL/Sources/Derived/GraphQL/` (not committed), generated from the committed schema
`Projects/hGraphQL/GraphQL/schema.graphqls`.

**To add a new query or mutation:**

1. Create a `.graphql` file under `Projects/hGraphQL/GraphQL/Octopus/<Feature>/`
2. Build the Ugglan scheme (its pre-action runs `scripts/codegen.sh`), or run `scripts/codegen.sh` directly. If the
   backend added the fields you need, first run `scripts/codegen.sh --update-schema` and commit `schema.graphqls`
3. Use the generated type in your OctopusImplementation

Never edit files in `Sources/Derived/` — they are generated and will be overwritten. SwiftGen output (assets,
strings) is committed: regenerate and commit it together with the asset / strings change. GraphQL output isn't
committed — commit the `.graphql` and `schema.graphqls` changes only.

## Module Gotchas

Non-obvious pitfalls per module — read the module's entry before changing its code.

### Any module

- On iOS 26, raising the keyboard in a text input inside a sheet makes the window retain the screen's SwiftUI
  environment and its whole view-model graph after dismissal. Screens that host a text input in a sheet attach
  hCoreUI's `.releasesKeyboardRetentionOnDeinit()`; `resignFirstResponder` / `endEditing` don't fix it.

### AddonsCore

- `AddonSource` raw values mirror Android's `AddonBannerSource` so the Datadog `flow` attribute is queryable across
  platforms — don't rename them.
- `submitAddons` and `confirmAddonRemoval` wrap the call in `Task.withMinimumDuration(.seconds(3))` so the processing
  screen is shown for a minimum time.
- ViewModels live in AddonsUI because they build hCoreUI types (`QuoteDisplayItem`, `QuoteSummary`).
- `AddonBanner.AddonType.pillowType` maps to hCore `PillowType`; render it with hCoreUI `AddonPillowView(pillow:)`.

### App

- `DI.initAndRegisterClient()` has near-identical staging and production registration blocks — when registering a
  new client, add it to the demo block and both environment blocks.
- `LoggedInNavigation.swift` is very large (1300+ lines): tabs, push handling and deep link handling all live there.
- `ApplicationState` transitions happen through a property observer (`didSet`), not a dedicated state machine.

### ChangeMileageCore and ChangeMileageUI

- The current quote's `id` is the id of the agreement being changed, not a quote; it must never be committed.
- `quotes` are sorted ascending by mileage, which the lower-mileage notice relies on. That notice is decided on the
  client (`isLowerThanCurrentSelected`); the API has no message for it.
- A successful commit posts `.mileageChanged`, which App observes to refetch contracts. Closing the processing screen
  after a successful commit posts `.openCrossSell` with `.changeMileage(contractId:)`, so the cross-sell sheet can
  recommend addons for that car.

### ChatCore and ChatUI

- The message list is flipped (`.flippedUpsideDown()`) so new messages appear at the bottom. Keep this in mind when
  reading layout code.
- New messages come from a 5-second polling timer. There is no WebSocket or push-based delivery.
- ChatCore's `NewConversationService` creates the conversation on the server when the first message is sent, then
  hands off to a `ConversationService`. ChatCore has no test target; its services are tested from ChatUI's tests.
- `ChatScrollViewDelegate` reads a private `UISheetPresentationController` property through KVC (`_sheetInteraction`)
  to block sheet dismissal while scrolling. This is fragile across iOS updates.
- `AskForRating` is triggered 2 seconds after the chat screen opens.
- `MessageView` renders text with `MarkdownView` (UITextView + MarkdownKit) on purpose: data detectors, partial
  selection and block markdown. Replacing it with `hText` + `AttributedString(markdown:)` was considered and rejected.

### ClaimsCore and ClaimsUI

- ClaimsCore's `Service/UploadClaimFileService.swift` holds `hClaimFileUploadService`, which is only a logging wrapper.
  The real upload client is in App (`OctopusClientsImplementation/SubmitClaim/SubmitClaimFileUploadOctopus.swift`).
- `FetchClaimDetailsService` falls back to a partner-claim lookup when a regular claim isn't found, but not on network
  errors. This is covered in `FetchClaimDetailsTests`.
- `ClaimDetailViewModel` polls claim details every 5 seconds to update the chat toolbar. There are no push-based
  updates.
- Cross-module actions go through `NotificationCenter`: `.openChat` from the detail view, `.startClaim` when resuming a
  draft, and `.openCrossSell`. When a claim with `showClaimClosedFlow` is dismissed, App's `LoggedInNavigation` posts
  `.openCrossSell` with `claim.asCrossSellInfo`.
- `ClaimDetailView`, `ClaimFilesViewModel` and `FileGridViewModel` reach into UIKit
  (`getTopViewControllerNavigation()` / `getTopViewController()`) to toggle the nav bar and present alerts.
- ViewModels live in the same file as their views (`ClaimDetailViewModel`, `ClaimFilesViewModel`,
  `FileGridViewModel`). ClaimsUI has no test target; the claims tests live in ClaimsCore.
- `ClaimsStore` doesn't animate; Home's section stack animates on `allActiveClaims`. Animate new claim surfaces in
  their view, not in the store.
- `asCrossSellInfo` tracks `ClaimStatus.title` (a localized string) as the status, so renaming the copy changes
  analytics.

### CrossSellCore

- `hasNewOffer` compares the recommended product ID against the last-seen ID. That ID is stored in `UserDefaults`, not
  in the `@PersistableStore` snapshot.
- Event names and parameters in `CrossSellTracking.swift` match Android's, so one analytics query covers both apps.
  Don't rename them.
- `CrossSellShownTracker` dedupes `shown` events per visit. Pair it with CrossSellUI's `onCrossSellShown`.
- `Tests/Experiments/` holds hCore feature-flag tests from before the split. They test hCore, not cross-sell.

### hCore

- `Dependencies.resolve()` calls `fatalError` if nothing is registered — there is no compile-time check.
- Date formatting extensions resolve `DateService` from DI, so they crash if it hasn't been registered (tests too).
- The global `log` is force-unwrapped (`(any Logging)!`, defaults to `DemoLogger`); App replaces it at startup.
- `TypeOfContract.resolve(for:)` falls back to a substring match before `.unknown`, which can silently pick the
  wrong type when raw values share substrings.
- `UnleashFeatureFlagsClient` has the Unleash URL and client keys inline in the source.
- `Localization.Locale` only supports Swedish locales.
- A `Task { [weak self] in … }` assignment inside a function expanded by AutomaticLog's `@Log` / `@LogAll` crashes the
  compiler ("Failed to produce diagnostic"). Move that function into an `extension`, which `@LogAll` doesn't touch.

### hGraphQL

- App must wire up several mutable globals at startup: `forceLogoutHook` (asserts if left at the default),
  `TokenRefresher.shared.onRefresh` (→ `AuthenticationService.exchange(refreshToken:)`), `urlSessionTaskDeleage`
  (sic — typo in the name) and `graphQlLogger` (defaults to `DemoLogger`).
- `onRefresh` and `forceLogoutHook` are set at the very start of `didFinishLaunching`, before any request can reach
  `TokenRefresher` — keep that ordering (see the comment in `AppDelegate`).
- `GraphQL/Octopus/TerminiateContracts` is misspelled; renaming it changes the generated output paths.
- hGraphQL/Apollo is not being phased out. Shared Kotlin reads (HedvigShared) are added alongside it, not as a
  replacement, and `GraphQLError` stays here. Don't frame hGraphQL as temporary or move types out of it for that reason.
- `ApolloClient.cache` is a static `InMemoryNormalizedCache`; there is no disk cache for GraphQL responses.
- Only App links hGraphQL, so feature modules and their previews never load the generated GraphQL code. Keep it that
  way: a type feature modules need (e.g. `DeleteAccountStatus`) belongs in hCore, and fragment → model initializers
  for hCore types live in App (`OctopusClientsImplementation/hCoreModels+Octopus.swift`), not in hCore.

### hCoreUI

- `DefaultStyling.installCustom()` configures the global UIKit appearances (navigation bar, tab bar, pickers) and
  must run at launch; App calls it from `AppDelegate`.
- `Toasts.shared.displayToastBar(toast:)` drops a toast whose text matches one already queued, so two different
  events with the same copy show once.

### HomeCore and HomeUI

- Only App depends on HomeUI. HomeUI depends on most feature modules, so depending on it pulls them all in and risks
  cycles. When a feature needs a Home view or a Home refresh, App passes it in: a view parameter, or a
  `NotificationCenter` post that App answers.
- Member state, important messages and quick actions all come from one `Home` query: `fetchHomeData()` loads all three;
  `fetchMemberState()`, `fetchQuickActions()` and `fetchImportantMessages()` send the same query and keep only their
  part. A failed `fetchHomeData()` sets both `fetchMemberStateError` and `fetchQuickActionsError`.
- `HomeStore` persists `toolbarOptionTypes`, which is why `ToolbarOptionType`'s declaration lives in hCore. HomeCore's
  test mocks are also compiled into HomeUI's tests (`sharedTestSources`).
- Toolbar buttons are a floating overlay in `ActiveHomeView` with the real nav bar hidden, except when the system
  toolbar is on the side (iPhone Duo, `isSystemToolbarOnSide`). Don't turn the button content into a `Label` (the bar
  would draw its own button and drop the tooltip). Only `ActiveHomeView` may set the bar's visibility — any
  `.toolbar(_, for: .navigationBar)` outside it swallows the switch on iOS 27.
- `QuickActionsViewModel.perform(_:)` is shared by Home and Help Center, so changing it changes both screens. The
  "hide cancellation" filter (`isCancelInsuranceHiddenFromHomeScreen`) lives in `homeQuickActions` (HomeUI's
  `Models/HomeStore+QuickActions.swift`) because Help Center must keep offering cancellation.
- `markPuppyGuideStoryAsRead(id:)` / `ratePuppyGuideStory(id:rating:)` update `HomeStore` optimistically, revert on
  failure and return the error; the caller (`PuppyArticleViewModel`) shows the toast.
- Ongoing quotes: the feature flag check (`isResumingOngoingShopSessionsEnabled`, an inverted kill switch) is in the
  store. Dismissed IDs are stored in `UserDefaults` per member (`DismissedOngoingQuotesTracker`) to survive logout, and
  are deliberately never pruned because `fetchOngoingQuotes()` turns network errors into `[]`.
- Home only hosts the Year in review entry point: `HomeVM` calls `YearInReviewStore.fetchStories()` with the Home
  fetches, and `HomeActionChips` shows `YearInReviewChip` only when `stories` isn't empty. The chip and App's
  `year-in-review` deep link set `HomeNavigationViewModel.yearInReview`, which App presents as
  `YearInReviewScreen(stories:)`.

### NotificationService

- This is an **app extension** without its own `Project.swift`: the `NotificationService` (dev) and
  `NotificationServiceProd` targets are declared in `Projects/App/Project.swift`, with entitlements in
  `Config/Dev` and `Config/Prod`.
- The app group name is derived from the bundle identifier (`group.` + bundle id without the last component). The app
  resets the count in `MainNavigation` (`resetBadge`, using `group.<app bundle id>`), so both sides must keep
  resolving to the same suite.

### Onboarding

- When a member adds missing info, the matching step is rebuilt with that contract's `missingData` cleared
  (`markStakeholderAdded`, `markPetChipIdAdded`, `markPaymentConnected`, via `markingAdded(contractId:)`). Screens
  read their contracts from `steps`, not from their initial route payload, so update `steps` instead of local screen
  state.
- `OnboardingStep.matches(_:)` compares cases and ignores associated values. Each case appears at most once per flow.
- `OnboardingStep` has a hand-written `maskedDescription` because `@Masked` can't be used on associated values.
  Keep the phone number and referral code masked when you add cases.
- Closing the flow with the dismiss button also sets `hasSeenOnboarding`, so it won't be shown again.
- `OnboardingNavigationRetainTests` guards against the route-count subscription retaining the ViewModel. Keep
  `[weak self]` in that sink.

### PaymentCore and PaymentUI

- `load()` is cached on `paymentDataFetchedAt` and skipped while in flight; `load(forceUpdate: true)` bypasses both.
- After a sheet finishes, refresh with `PaymentStore.refreshStatusDetached()`, not an inline `Task` capturing the
  view: the sheet is torn down before the fetch completes.
- `connectedPaymentMethod(for:)` merges `defaultPayinMethod` with `payinMethods` and prefers an active match over a
  pending one for the same provider.
- `SwishDeepLink.canOpen` needs `swish` under `LSApplicationQueriesSchemes` in both Info.plists, otherwise iOS returns
  `false`. The Swish consent poll uses `try await Task.sleep(for:)` so cancellation exits the loop.
- `PaymentMethod`, `PaymentMethod.InvoiceDelivery` and `PaymentMethodSetupType` implement `MaskedValue` by hand
  (associated values can't carry `@Masked`); keep account numbers, phone numbers and emails masked when adding cases.
- `DirectDebitSetup` hosts `TrustlyIosSdk`'s `TrustlyWKWebView`. Success/error/abort and the BankID hand-off arrive
  as checkout events on the SDK's bridge. **Don't re-add URL sniffing or a `bankid://` scheme handler**; Android has
  none either. The inner `WKWebView` is `internal`, so it's reached via `subviews`, and it ships with a fixed frame
  and no constraints, hence the `autoresizingMask`.
- `PaymentData.PaymentStatus.hasFailed` is true only for `.addedtoFuture`, not `.failedForPrevious`.
- Kivra (invoice) methods can only be removed, not changed, in `PaymentMethodDetailScreen`.
- The default method can't be removed. "Choose primary" only shows with 2+ active methods.

### ProfileCore and ProfileUI

- ProfileCore's `ProfileService` is only a logging wrapper; the real GraphQL client is App's `ProfileClientOctopus`.
  Profile doesn't link hGraphQL, so network needs go through `ProfileClient` (e.g.
  `getDeviceIdentifier()` for `InformationScreen`).
- Profile reaches Home only through App: `MyInfoViewModel.save()` posts `.memberContactInfoUpdated`, which App
  answers with `HomeStore.fetchMemberState()`, and App passes HomeUI's `RenewalCardView` in through
  `ProfileNavigation(renewalCard:)`.
- `ProfileStore.init()` reads the push notification authorization in a `Task`, skipped outside an `.app` bundle
  (hostless unit tests).
- `DeleteAccountViewModel` takes `ClaimsStore` and `ContractStore` to check for active claims/contracts before
  allowing deletion. Delete-request state is persisted with hCore's `DeleteAccountStatus`, not the store.
- Dev Settings can reset `OnboardingPresentationState.hasSeenOnboarding`.

### SubmitClaimChat

- The client never knows the step sequence in advance; don't hardcode step order.
- `ClaimIntentStepHandler` and every step subclass are each marked `@Observable`. A new step subclass needs its own
  `@Observable`, or its properties won't update the UI and nothing fails to compile.
- `SubmitClaimTaskStep` polls `getNextStep(claimIntentId:)` until the server-side task completes.
- `ClaimChatScrollCoordinator` decides whether the input floats at the bottom, merges with the content, or shows a
  "scroll to bottom" button. Scroll changes are easy to break; test regret and long forms.
- The global `disableSubmitChatClaimAnimations` comes from Dev Settings (`isSubmitClaimAnimationsEnabled`) and zeroes
  the chat animation timings.
- Dismiss confirmation depends on the `isResumeClaimEnabled` flag: when it's on, the alert only shows for resumable
  intents (resume-draft copy); when it's off, the generic claims alert always shows. The outcome screen posts
  `.claimCreated` on deinit.

### YearInReviewCore and YearInReviewUI

- The `showYearInReview` flag is checked in `YearInReviewStore`, not in the views: `fetchStories()` empties `stories`
  while it is off and the store refetches when it changes, so an entry point only checks that `stories` isn't empty.
- `fetchStories()` fetches once per session. It keeps the fetch as a `@Transient` `Task`, so a call while it is in
  flight (a deep link during Home's fetch) awaits it. The task is cleared when the fetch fails or the flag turns off.
- The backend localizes the stories, so the store drops them (persisted ones too) and refetches when
  `Localization.Locale.currentLocale` changes.
- `stories` is persisted so entry points show on a cold start, which is why `Story` and its nested types are
  `Codable` and `Sendable`. API articles have no id, so `YearInReviewClientOctopus` uses each one's position as
  `Story.id`.
- `YearInReviewScreen` has no loading or empty state; present it only with at least one story. Time paused (held, or while
  a story's action URL opens) doesn't count towards a story's duration. The view model owns the playback Task:
  `startPlaying()`/`stopPlaying()` run on appear/disappear, a switch cancels it, and it restarts once the next story
  is shown.
- All video stories play in one player, `StoryVideoPlayback`, owned by the view model; a switch swaps its item.
  It loads every video's size and first frame (poster) from its asset up front. A switch to a video story waits for
  both (or `StoryConstants.videoLoadTimeout`) with the current story still on screen, and a first video story stays
  hidden (`isShowingContent`) until then, so the media never lays out at a guessed size and jumps. The poster sits
  behind the player layer, which is transparent until it has decoded a frame, so the switch shows the video at once;
  don't put the poster on top or hide it on a timer.
- YearInReviewCore's `StoryVideoCache` (an actor) keeps the videos in the caches directory. `StoryVideoPlayback`
  fills it when the stories screen opens, in a detached task that outlives the screen: it first removes files older
  than `StoryVideoCache.defaultMaxAge`, since iOS has no file expiry of its own, then downloads the missing videos
  in story order. A video plays (and loads its size and poster) from its file once it is there; one streaming while
  its download ends keeps streaming until it is shown again. The store does not prefetch videos on purpose, so
  Home's fetch never downloads media.
- Videos and GIFs loop only when the story's `loopMedia` is set; otherwise they play once and hold the last frame.

### Other modules

- `Discount.id` (CampaignCore) is a fresh `UUID().uuidString` on every init and `==` compares only `id`, so two
  discounts with the same code are never equal.
- ChangeTierCore's `Tests/MockData.swift` and `Tests/TierFixtures.swift` are also compiled into ChangeTierUI's tests
  (`sharedTestSources` in ChangeTierUI's `Project.swift`), so changing them can break both test targets.
- EditStakeholdersCore defines its own `Contract` / `Agreement` / `ProductVariant` (`Models/ContractModel.swift`),
  returned by `EditStakeholdersClient.fetchContracts()`. It is not ContractsCore's `Contract`.
- TerminateContractsUI opens the move flow through the `moveContract` deep link (posting `.openDeepLink` after the flow
  is dismissed), not by importing MoveFlowUI. Keep it that way to avoid a module dependency.
- TerminateContractsUI's `TerminationFlowNavigationViewModelRetainTests` checks the ViewModel is released while its
  router lives. Progress is re-armed with `withObservationTracking` on `router.routeTypes`; keep the `[weak self]`.
- AuthenticationCore's `OTPState` is `@Observable` but not `@MainActor`, unlike the rest of the project's state. It is
  shared across the OTP screens via `@Environment`.
- ChangeTierCore and SubmitClaimChat both define a public `Deflection`; a file importing both must qualify the name.
- ChangeTierUI's `ChangeTierNavigationViewModel.vm` is an implicitly unwrapped optional. In the multi-contract path it
  is only set once a contract is selected, so it must be assigned before `ChangeTierLandingScreen` is shown.
- EditStakeholdersCore has no demo client and no test target: the mock `EditStakeholdersClient` lives in
  EditStakeholdersUI's `Tests/MockData.swift`, and the stakeholder logic is tested through EditStakeholdersUI's
  ViewModels.
- InsuranceEvidence keeps `InsuranceEvidenceClient` and `InsuranceEvidenceClientDemo` in `Service/Client/`, not the
  usual `Service/Protocols/` and `Service/DemoImplementation/`.
- Codegen (`Projects/Codegen`, a macOS tool with its own `Codegen.xcodeproj`) introspects the dev endpoint
  `apollo-router.dev.hedvigit.com` on `--update-schema`; without that flag it never touches the network. Before
  generating, it deletes `Sources/Derived/GraphQL/` in every module under `Projects/`.
- Forever's `Components/InivtationTable.swift` has a typo in its name; search for "Inivtation".

## UI Components

Use hCoreUI components and tokens (`hForm`, `hSection`, `hRow`, `hText`, `hButton`, `hTextColor…`, `.padding16`)
instead of raw SwiftUI. The catalog is in `.claude/rules/design-system.md`, which loads with view files.

## Localization

All user-facing strings via generated `L10n` constants:
```swift
L10n.ClaimStatus.title
L10n.General.errorBody
```

Keys come from Lokalise: `scripts/translations.sh` (run by the weekday `UpdateLocalization` workflow) overwrites
`Localizable.strings`, so a key added there by hand disappears on the next pull. Add new keys in Lokalise; on
prototype branches use `"literal"  //L10n.key` until the key exists.

## Code Style

- **Line length**: 120 characters
- **Indentation**: 4 spaces
- **Sorted imports**
- swift-format (`.swift-format`) enforces these, pinned to the version `scripts/install-swift-format.sh` builds
  (CI uses the same). Format the Swift files you changed with
  `build/swift-format/.build/release/swift-format format -i <files>`; run the install script first
  if it's missing. Not `xcrun swift-format`: Xcode's is a different version and formats differently.
- The pre-commit hook (installed by `scripts/githooks.sh`) formats staged Swift files with that binary, skipping
  `Derived/`, and refuses the commit if the binary isn't built. It works from linked worktrees too (it uses the main
  checkout's `build/`). The `SwiftFormat` workflow opens a fix-up PR for anything missed.
- `.swiftlint.yml` exists, but no hook or CI job runs SwiftLint, so nothing enforces its rules.

## Working Style

- When a step doesn't need input, keep going, and put status notes in the same message as the next action. Stop and
  ask only when you can't continue without an answer (unclear requirements included — don't guess), or before anything
  destructive or outside this repo: deleting data, force-pushing, changing shared config.
- A PostToolUse hook (`.claude/hooks/accessibility-check.sh`) runs the accessibility CI checker on every edited file in
  `Projects/*/Sources/` and reports findings back. Fix them, or explain why one doesn't apply.
- `@accessibility-agent` (labels, reading order, focus) and `@test-agent` (test generation and debugging) run on
  request or before a PR, not after every change. Purely visual tweaks don't need new tests.

## Don'ts

1. **Prefer ViewModels over stores for new features** — reach for an `AppStore` (in `AppStateContainer`) only when
   state genuinely needs to be shared across views and survive view lifecycles
2. **Do NOT use `ObservableObject` / `@Published`** — nothing in the repo does. Use `@MainActor @Observable class`. To
   watch one from outside a view use `object.publisher(for: \.property)` (hCore) and hold the `AnyCancellable`
3. **Do NOT use raw SwiftUI `NavigationStack` / `NavigationLink`** — use `hNavigationStack` with
   `NavigationRouter` (the old `RouterHost` / `Router` no longer exists)
4. **Do NOT use raw SwiftUI `Form`/`Section`/`Text`/`Button`** — use `hForm`/`hSection`/`hText`/`hButton`
5. **Do NOT use TCA / ComposableArchitecture**
6. **Do NOT omit `@MainActor`** on ViewModels, `AppStore` types, and service protocols
7. **Do NOT hardcode user-facing strings** — use `L10n.X.Y.z`
8. **Do NOT create services without the Protocol + DemoImplementation + OctopusImplementation triple**
   (OctopusImplementation goes in `Projects/App/Sources/Service/OctopusClientsImplementation/`)
9. **Do NOT skip `TrackingViewNameProtocol`** on navigation enums
10. **Do NOT apply `.withDismissButton()` after `.embededInNavigation(...)`** — it must always come before it in the
    modifier chain, so the dismiss button is part of the content inside the navigation stack
11. **Do NOT silence Swift 6 concurrency errors** with `@unchecked Sendable`, `nonisolated(unsafe)` or
    `@preconcurrency` — fix the isolation instead. The repo has about two dozen of these, mostly in App and hCore;
    don't add to them
