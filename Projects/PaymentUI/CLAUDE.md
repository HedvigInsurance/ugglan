# PaymentUI

SwiftUI screens built on `PaymentCore`. Payments tab and everything around a member's payment methods: pay-in setup and management (Trustly, Swish, Kivra/invoice), payout setup (Nordea, Swish, Trustly), upcoming/ongoing payments with breakdowns, payment history, and overdue-payment recovery. Also exposes the pay-in entry points Home and Onboarding present.

## Architecture

`PaymentStore` (PaymentCore) is the single source of truth; screens observe it with `@AppObservedObject` and small per-flow ViewModels own one mutation each.

- `PaymentStore` (PaymentCore) — `connectPaymentPrompt` is the single connect-payment-card decision (`nil` = no card); Home adds only its member-state gate. `@MainActor @PersistableStore final class PaymentStore: AppStore`. Observable: `paymentData`, `ongoingPaymentData`, `paymentStatusData`, `paymentHistory`, `missedPaymentData`, `paymentDataFetchedAt`; `@Transient` per-fetch loading/error flags. Async: `load(forceUpdate:)`, `fetchPaymentStatus()`, `getHistory()`, `getMissedPayment()`. Layout flags (`showsPayinSection`, `showsConnectPayment`, `showsConnectPayout`, `showsPayoutSection`, …) combine `paymentStatusData.layout` with the connected methods. `PaymentStore.refreshStatusDetached()` is how sheet completions refresh — detached so it outlives the sheet's teardown.
- ViewModels — `PaymentActionViewModel` (`Helpers/`) runs one injected mutation on a method: `processingState`, `isLoading`, `errorMessage`, `perform() -> Bool`. Built by `.setDefault(_:)` / `.setDefaultPayout(_:)` / `.remove(_:)` and driven by the shared `PaymentMethodActionSheet`. Standalone: `SwishPayinConsentViewModel` (`setupPaymentMethod(.swishPayin)` + QR code + polling), `NordeaPayoutSetupViewModel`, `SwishPayoutSetupViewModel`, `PaymentOverdueScreenViewModel`, `PaymentsViewModel`, `PaymentsHistoryViewModel`. `PaymentsNavigationViewModel` holds `paymentsRouter` plus the `showAddPaymentMethod` / `showChooseDefaultPaymentMethod` sheet flags.
- Service (PaymentCore) — `hPaymentClient`: `getPaymentData`, `getPaymentStatusData`, `getPaymentHistoryData`, `getMissedPaymentData`, `setupPaymentMethod(_:)`, `getPaymentSetupStatus(orderId:)`, `chargeOutstandingPayment()`, `setDefaultPaymentMethod(_:)`, `setDefaultPayoutMethod(_:)`, `removePaymentMethod(_:)`. `hPaymentService` wraps it with `@Log`. Octopus implementation is in `Projects/App/Sources/Service/OctopusClientsImplementation/PaymentsClientOctopus.swift` (`PaymentMethodsQuery(version: 2)`); demo is `hPaymentClientDemo` in PaymentCore.
- Models (PaymentCore) — `PaymentStatusData` (`payinMethods`, `payoutMethods`, `availableMethods`, `missingConnection`, `layout`; computed `availablePayin/PayoutMethods`, `defaultOrFirstDefaultPayin/PayoutMethod`, `activePayin/PayoutMethods`, `selectablePayin/PayoutMethods`, `selectableMethods(for:)`, `canChooseDefaultPayin/PayoutMethod`, `connectedPaymentMethod(for:)`). `ConnectedPaymentMethod` = `status` + `isDefault` + `method: PaymentMethod` (`.trustly(bankAccount)`, `.nordea(bankAccount)`, `.swish(phoneNumber)`, `.invoice(delivery)`, `.unknown`); `provider: PaymentProvider` is derived from the case. `AvailablePaymentMethod` (provider + supportsPayin/Payout), `PaymentDirection` (`.payin`/`.payout`), `PaymentMethodSetupType`, `PaymentSetupResult` (status, `orderId`, url, errorMessage), `PaymentLayout` (`.qasaOnly`/`.other`).
- Display copy and presentation live on `PaymentProvider` extensions here: `Models/PaymentProvider+UI.swift` (`payinTitle/Subtitle`, `payoutTitle/Subtitle`, `title(for:)`, `image(size:)`, `chooseDefaultImage(size:)`, info texts; `from(providerString:)` is parsing and lives in PaymentCore) and `Navigation/PaymentProvider+Presentation.swift` (`payin/payoutSetupPresentationStyle/Options`). `Models/ConnectedPaymentMethod+UI.swift` gives a connected method its `item: ItemModel` (row) and `missedPaymentRow` (the overdue breakdown's label/value pair) and sorts connected methods for display (`sortedForDisplay(direction:)`); the strings behind them are private. `Models/PaymentData+Tracking.swift` gives `PaymentData` and `MissedPaymentData` their `TrackingViewNameProtocol` names (`@retroactive`, since the protocol is hCoreUI's and the types are PaymentCore's).

## Key Files

### Navigation and entry points
- `Sources/Navigation/PaymentNavigation.swift` — `PaymentsNavigation` (`hNavigationStack` + `NavigationRouter`), `PaymentsNavigationViewModel`, `PaymentsRouterAction` (`.discounts`, `.history`, `.paymentMethod(provider:)`, `.paymentMethods`), shared `paymentsDestination(for:)`, and `.withPaymentsPresentations(_:)` (environment object + choose-default and add-method sheets).
- `Sources/Navigation/PayoutNavigation.swift` — standalone payout stack; `PayoutRouterActions.selectedPayoutMethod` is the only route (the picker is a sheet).
- Public presentation modifiers, all detents: `.handleAddPaymentMethod(presented:)` (`Payin/AddPaymentMethodScreen.swift`), `.handlePaymentMethods(presented:)` (`Payin/PaymentMethodsNavigation.swift`, wraps the list in its own stack), `.handlePayinSetupDeepLink(provider:)` (`Payin/PayinSetup+modifier.swift`, the deep-link entry that opens one provider's setup directly), `.handleMissedPayment(data:)`. Internal: `.handlePayinSetup(for:additionalOptions:completion:)` opens the provider's setup screen (with `completion: .showConfirmation`, followed by a non-swipeable `AddPaymentMethodScreen` confirmation; the deep-link entries reuse it), `.handleChangePayoutMethod(presented:)` the payout picker.

### Pay-in (`Sources/Screens/Payin/`)
- `PaymentMethodListScreen.swift` — connected pay-in methods; empty state offers to add one; "choose primary" only with 2+ active methods.
- `PaymentMethodDetailScreen.swift` — one provider's method: info rows, change (Trustly/Swish) and remove; the default method can't be removed (InfoView instead).
- `AddPaymentMethodScreen.swift` — `public`. Supplies the pay-in half of `PaymentConnectFlowView` (copy, `availablePayinMethods`, `.handlePayinSetup`). Standalone in a detent, or hosted by a flow with a `Heading`, `connectedProvider` and `onFinished` (Onboarding).
- `ChooseDefaultPaymentMethodScreen.swift` — pick the primary method, for either `PaymentDirection` (payin from `PaymentsNavigationViewModel`, payout from `PayoutSelectedMethodScreen`). `ConfirmDefaultPaymentMethodScreen.swift` and `RemovePaymentMethodScreen.swift` are thin wrappers over `PaymentMethodActionSheet`, supplying their hero, copy and `PaymentActionViewModel` factory.
- `SwishPayinConsentScreen.swift` — the whole Swish pay-in flow in one height detent: fetches its own order on appear (`.loading`), shows the QR code for the returned URL and opens Swish when installed, polls `getPaymentSetupStatus(orderId:)` every 2 s for as long as the screen is up, retry on failure. Pay-in asks for no phone number. `SwishExplanationScreen.swift` — the "how recurring Swish works" sheet, reached from the consent screen's help link.

### Payout (`Sources/Screens/Payout/`)
- `PayoutSelectedMethodScreen.swift` — connected payout methods (read-only rows; payout has no detail screen), "add payout method", and "choose primary" with 2+ active methods; or the missing-payout/missing-payin states. `PayoutChangeMethodScreen.swift` — the pay-out half of `PaymentConnectFlowView`, then the provider setup detent (its own `paymentMethodRouter`, since Nordea/Swish setup is `embededInNavigation`). `NordeaPayoutSetupScreen.swift`, `SwishPayoutSetupScreen.swift` — entry forms.

### Cards, shared views (`Sources/Viewables/`, `Sources/Screens/ConnectPayments/`)
- `PaymentMethodRow.swift` — two rows, because they behave differently: `PaymentMethodRow` (tappable, or inert when pending; `init(primary:)` for the one already in use, `init(readOnly:)` for rows that lead nowhere), `PaymentMethodSelectableRow` (radio, disabled when pending; takes a `ConnectedPaymentMethod` or a `PaymentProvider` + `PaymentDirection`).
- `PaymentConnectFlowView.swift` — the shared pick → connect → confirm screen for both directions. Picker and confirmation share one `hForm` so `PaymentConnectionGraphic` stays mounted and morphs; each direction attaches its own setup presentation from outside.
- `PaymentMethodActionSheet.swift` — the shared confirm-this-change sheet (hero + method row + error + confirm/cancel). `PaymentAttentionCard.swift` — the shared warning card behind `MissedPaymentCardView` and `ConnectPaymentCardView`.
- `PaymentMethodPickerList.swift` — radio list of available providers + connect/cancel buttons. `PaymentConnectionGraphics.swift` — `paymentMethodTile()`, `PaymentMethodPickerGraphic`, `PaymentConnectionPairGraphic`, `StatusBadge`, `SwishPillow`. `PaymentErrorLabel.swift`, `PaymentMethodInfoView.swift`.
- `ConnectPaymentCard.swift` — `ConnectPaymentCardView(onConnectPayment:)`, the needs-setup / overdue card shown on Home and the payments tab; renders a `PaymentAttentionCard`. `ConnectPayoutCard.swift`. `DirectDebitSetup.swift` (+ `TrustlyWebViewCoordinator`, `DirectDebitResult`) — Trustly web flow.

### Payments, history, overdue
- `Sources/Screens/PaymentsView.swift`, `PaymentDetails/`, `PaymentsHistoryView.swift`, `MissedPaymentScreen.swift`, `PaymentOverdueCardView.swift` — unchanged in shape; `PaymentsView` shows the primary pay-in method row and links to the methods list.

### Helpers
- `Sources/Helpers/PaymentActionViewModel.swift`, `SwishDeepLink.swift` (`canOpen`, `open(_:)`), `PaymentData+titleView.swift`.

## Dependencies

- Imports: hCore, hCoreUI, PaymentCore, CampaignCore, CampaignUI (via Project.swift). Also AppStateContainer, Combine, WebKit (Trustly), CoreImage (QR), UIKit (Swish deep link) at the file level.
- Depended on by: App (`PaymentsNavigation`, `PayoutNavigation`, `PaymentDetailsView`, the `handle*` presentation modifiers), HomeUI (`ConnectPaymentCardView`, `MissedPaymentCardView`, `.handlePaymentMethods`), Onboarding (hosts `AddPaymentMethodScreen`).
- Tests: `Tests/ViewModelTests` reuse PaymentCore's `PaymentMockData.swift` through `sharedTestSources` in `Project.swift`; `PaymentDependencySuite` is declared in both test targets.

## Deep links

`connect-payment` → `.handlePaymentMethods`. `connect-swish` and `direct-debit` both go through `.handlePayinSetupDeepLink`, setting `HomeNavigationViewModel.payinSetupProvider` to `.swish` / `.trustly` (trustly lands straight in the web view). All wired in `LoggedInNavigation`.

## Gotchas

- **`load()` is cached** on `paymentDataFetchedAt` and skipped while in flight; `load(forceUpdate: true)` bypasses both.
- **Refresh after a sheet finishes with `PaymentStore.refreshStatusDetached()`**, never an inline `Task` capturing the view — the sheet is torn down before the fetch completes.
- **`connectedPaymentMethod(for:)`** merges `defaultPayinMethod` with `payinMethods` and prefers an active match over a pending one for the same provider.
- **`SwishDeepLink.canOpen`** needs `swish` under `LSApplicationQueriesSchemes` in both Info.plists or iOS answers `false`. The consent poll keeps `try await Task.sleep(for:)` so cancellation exits the loop.
- **Localisation keys come from Lokalise.** `Strings.swift` is generated from `Localizable.strings` (committed, regenerated by `scripts/swiftgen.sh`); a key hand-added to `.strings` disappears on the next translations pull and its `L10n.x` accessor stops compiling. On prototype branches use `"literal"  //L10n.key`.
- **`hRadioOptionList` needs a `.sectionContainerStyle(.transparent)` section** or it draws a second card.
- **`PaymentDetailsView` is public**: Home presents it for the upcoming-payment tile.
- **`DirectDebitSetup`** hosts `TrustlyIosSdk`'s `TrustlyWKWebView`. Success/error/abort and the BankID hand-off arrive as checkout events on the SDK's bridge — **do not re-add URL sniffing or a `bankid://` scheme handler**; Android has none either. The inner `WKWebView` is `internal`, so it is reached via `subviews`, and ships with a fixed frame and no constraints, hence the `autoresizingMask`.
- **`PayinMethodStatus.hasFailed`** is true only for `.addedtoFuture`.
- **Kivra** methods can only be removed, not changed, from `PaymentMethodDetailScreen`.
