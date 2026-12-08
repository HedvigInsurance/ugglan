# ClaimsCore

UI-free data layer for claims after submission: `ClaimModel` and `ClaimInProgressModel`, `ClaimsStore`, the
fetch/detail/upload client protocols, their service wrappers and the demo clients. No hCoreUI; the
`TrackingViewNameProtocol` conformance and pill colour for `ClaimModel` live in ClaimsUI.

## Key Files
- `Sources/ClaimStore.swift` — `@MainActor @PersistableStore @Observable final class ClaimsStore: AppStore`.
  Observable: `activeClaims`, `historyClaims`, `files` (per claim id), `claimInProgress`, `allActiveClaims`
  (`ActiveClaimType`: `.claim` / `.claimInProgress`, rebuilt whenever either input changes). Async:
  `fetchActiveClaims()`, `fetchHistoryClaims()`, `fetchClaimInProgress()`, `deleteClaimInProgress()`.
  `startClaimType` is the claim-flow input, treating an expired draft as no draft. Re-fetches the draft when the
  `isResumeClaimEnabled` feature flag flips.
- `Sources/Models/ClaimModel.swift` — `ClaimModel` (`@Loggable`, masked free text / audio URL / handler email),
  nested `ClaimStatus` (+ `title`), `ClaimOutcome` (+ `text`), `ClaimDisplayItem`; `statusParagraph`;
  `asCrossSellInfo` for the post-claim cross-sell.
- `Sources/Models/Deflection.swift` — `Deflection` (+ `InfoBlock`), the deflect content shown in the claim flow and
  for Home's sick-abroad quick action; its parts (`Partner`, `LinkOnlyPartner`, `DeflectQuestion`) are in hCore
- `Sources/Models/ClaimInProgressModel.swift` — the resumable draft; `isExpired` after 7 days.
- `Sources/Service/Protocols/FetchClaimsClient.swift` — `hFetchClaimsClient`
- `Sources/Service/Protocols/FetchClaimDetailsClient.swift` — `hFetchClaimDetailsClient`,
  `FetchClaimDetailsService` (`getWithPartnerFallback()` retries as a partner claim on `.noClaimFound`),
  `ClaimDetailsType`, `FetchClaimDetailsError`
- `Sources/Service/Protocols/UploadClaimFileClient.swift` — `hClaimFileUploadClient`
- `Sources/Service/UploadClaimFileService.swift` — `hClaimFileUploadService` (logging wrapper),
  `ClaimFileUploadResponse`, `FileUpload`
- `Sources/Service/Models/UploadFileResponseModel.swift` — audio upload response
- `Sources/Service/DemoImplementation/` — `FetchClaimsClientDemo`, `FetchClaimDetailsClientDemo`,
  `hClaimFileUploadClientDemo`
- Octopus implementations: `Projects/App/Sources/Service/OctopusClientsImplementation/FetchClaimClientOctopus.swift`,
  `FetchClaimDetailsClientOctopus.swift` and `SubmitClaim/SubmitClaimFileUploadOctopus.swift`

## Dependencies
- hCore, ChatCore (`Conversation`), CrossSellCore (`CrossSellInfo`), AppStateContainer, AutomaticLog
- Depended on by: ClaimsUI, HomeCore (`Deflection`), HomeUI (`ClaimsStore`), ProfileUI (`ClaimsStore`, `ClaimModel`), SubmitClaimChat
  (`ClaimModel`, `Deflection`), App (Octopus clients, DI, `ClaimsStore` / `FetchClaimDetailsService` in `LoggedInNavigation`)

## Tests
- `Tests/FetchClaimsTests.swift`, `Tests/FetchClaimDetailsTests.swift` — store fetches and the partner-claim
  fallback, with `Tests/MockData.swift` (`MockFetchClaimsService`, `createMockFetchClaimService`). Suites are
  `.serialized` because they register clients in `Dependencies.shared`.

## Gotchas
- **`ClaimsStore` doesn't animate.** It used to wrap its claim assignments in `withAnimation`; Home's section stack
  (`HomeSheetContent` in `ActiveHomeView.swift`) now animates on `allActiveClaims` instead. Animate new claim
  surfaces in their view, not in the store.
- **`asCrossSellInfo` uses `ClaimStatus.title`** (a localized string) as the tracked status, so renaming the
  copy changes analytics.
