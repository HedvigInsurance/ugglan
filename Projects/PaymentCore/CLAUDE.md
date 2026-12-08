# PaymentCore

UI-free data layer for payments: the payment, payment-status, history, notice and missed-payment models,
`PaymentStore`, the `hPaymentClient` protocol, the `hPaymentService` wrapper and the demo client. No SwiftUI or
hCoreUI; `TrackingViewNameProtocol` conformances for the models live in PaymentUI.

## Key Files
- `Sources/PaymentStore.swift` — `@MainActor @PersistableStore @Observable final class PaymentStore: AppStore`.
  Observable: `paymentData`, `ongoingPaymentData`, `paymentStatusData`, `paymentHistory`, `missedPaymentData`,
  `showsPaymentBadge`, `showsRetryChargeNotice`; `@Transient` per-fetch loading/error flags. Async:
  `fetchAllPaymentData(forceUpdate:)`, `load(forceUpdate:)`, `fetchPaymentStatus()`,
  `fetchPaymentNoticeData(forceUpdate:)`, `getHistory()`, `getMissedPayment(forceUpdate:)`. Layout flags
  (`showsPayinSection`, `showsConnectPayment`, `showsConnectPayout`, `showsPayoutSection`, …) and
  `connectPaymentPrompt` (the single connect-payment-card decision, `nil` = no card) combine
  `paymentStatusData.layout` with the connected methods. `PaymentStore.refreshStatusDetached()` is how sheet
  completions refresh — detached so it outlives the sheet's teardown.
- `Sources/Models/PaymentStatusData.swift` — `PaymentStatusData` (`payinMethods`, `payoutMethods`,
  `availableMethods`, `missingConnection`, `layout`; computed `availablePayin/PayoutMethods`,
  `defaultOrFirstDefaultPayin/PayoutMethod`, `activePayin/PayoutMethods`, `selectablePayin/PayoutMethods`,
  `selectableMethods(for:)`, `canChooseDefaultPayin/PayoutMethod`, `connectedPaymentMethod(for:)`),
  `ConnectedPaymentMethod` (`status`, `isDefault`, `isPending`, `method: PaymentMethod`; `provider` is derived),
  `PaymentMethod` (`.trustly(bankAccount)`, `.nordea(bankAccount)`, `.swish(phoneNumber)`, `.invoice(delivery)`,
  `.unknown`), `PaymentProvider`, `PaymentDirection` (`.payin`/`.payout`), `AvailablePaymentMethod`,
  `PaymentMethodSetupType`, `PaymentSetupResult`, `PaymentLayout` (`.qasaOnly`/`.other`),
  `MissingPaymentConnection`, `PayinMethodStatus`, `ConnectPaymentPrompt`
- `Sources/Models/PaymentProvider+Parsing.swift` — `PaymentProvider.from(providerString:)`, the backend
  provider-name mapping (App's Octopus client uses it)
- `Sources/Models/PaymentData.swift` — `PaymentData` (upcoming/ongoing payment with `PaymentStack`, contracts,
  periods, price breakdown), `Sources/Models/PaymentHistoryData.swift`, `Sources/Models/MissedPaymentData.swift`
- `Sources/Models/PaymentNoticeData.swift` — `PaymentNoticeData` and the internal `PaymentNoticeBadgeTracker`
  (UserDefaults-backed "seen" state behind the Payments tab badge)
- `Sources/Service/Protocols/PaymentClient.swift` — `hPaymentClient` and `PaymentError`
- `Sources/Service/PaymentService.swift` — `hPaymentService`, wraps the injected client with `@Log`
- `Sources/Service/DemoImplementation/PaymentClientDemo.swift` — `hPaymentClientDemo`
- Octopus implementation: `Projects/App/Sources/Service/OctopusClientsImplementation/PaymentsClientOctopus.swift`

## Dependencies
- hCore, CampaignCore (`Discount` in `PaymentData`), AppStateContainer, AutomaticLog
- Depended on by: PaymentUI, HomeUI (`PaymentStore`, `ConnectPaymentPrompt`, `PaymentStatusData`), Onboarding
  (`PaymentProvider`), App (`PaymentsClientOctopus`, `OnboardingClientOctopus`, DI, `PaymentStore` in
  `LoggedInNavigation`)

## Tests
- `Tests/` — model, service and store tests, all nested in `PaymentDependencySuite` (`.serialized`, because
  they share `Dependencies.shared` and the store persistence). `PaymentMockData.swift` holds
  `MockPaymentService`/`MockPaymentData`, `PaymentStatusData.test(...)` and the `PaymentTestMethod` fixtures;
  PaymentUI's tests compile the same file via `sharedTestSources`.

## Gotchas
- **`load()` is cached** on `paymentDataFetchedAt` and skipped while in flight; `load(forceUpdate: true)`
  bypasses both. Notice and missed-payment fetches cache the same way.
- **Refresh after a sheet finishes with `PaymentStore.refreshStatusDetached()`**, never an inline `Task`
  capturing the view — the sheet is torn down before the fetch completes.
- **`connectedPaymentMethod(for:)`** merges `defaultPayinMethod` with `payinMethods` and prefers an active
  match over a pending one for the same provider.
- **`PayinMethodStatus.hasFailed`** is true only for `.addedtoFuture`.
- **Masking**: `PaymentMethod`, `PaymentMethod.InvoiceDelivery` and `PaymentMethodSetupType` implement
  `MaskedValue` by hand because associated values can't carry `@Masked`; keep account numbers, phone numbers
  and emails out of the log when adding cases.
