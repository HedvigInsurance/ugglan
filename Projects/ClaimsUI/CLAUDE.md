# ClaimsUI

SwiftUI screens built on `ClaimsCore`: the active-claim cards for Home, the claim detail screen with file upload
and chat access, the file grid reused by the claim submission flow, and the claim history screen.

## Architecture
- Screens observe `ClaimsStore` (ClaimsCore) with `@AppObservedObject`; `@MainActor @Observable` ViewModels on
  top hold polling timers and view-local state: `ClaimsViewModel` (60 s active-claims poll),
  `ClaimHistoryViewModel`, `ClaimDetailViewModel` (5 s poll for new chat messages, file upload via
  `hClaimFileUploadService`), `ClaimFilesViewModel`, `FileGridViewModel`.
- `ClaimDetailViewModel` fetches the single claim through `FetchClaimDetailsService` (ClaimsCore) and writes files
  back into the store with `setFiles(_:for:)`.

## Key Files
- `Sources/Views/ClaimsCard.swift` — `ClaimsCard` (+ `ClaimsViewModel`): one card or a horizontal scroll of
  `ClaimStatusCard`s, embedded by HomeUI and ProfileUI
- `Sources/Views/ClaimStatusCard.swift` — card with type, date, `ClaimStatusBar`, outcome `ClaimPills` and a
  details button; `ClaimModel.previewData(...)` for previews
- `Sources/Views/ClaimStatusBar.swift`, `ClaimSection.swift` — status segments and the multi-claim scroll wrapper
- `Sources/Views/ClaimDetailView.swift` — `ClaimDetailView` (+ `ClaimDetailViewModel`): status, info, chat row,
  free text, details, file upload and documents
- `Sources/Views/ClaimFilesView.swift` — `ClaimFilesView` (+ `ClaimFilesViewModel`, `FileUrlModel`)
- `Sources/Views/FilesGridView.swift` — `FilesGridView` (+ `FileGridViewModel`, `.hFileGridAlignment`), also used
  by SubmitClaimChat's upload and summary steps
- `Sources/Views/ClaimHistoryScreen.swift` — `ClaimHistoryScreen` (+ `ClaimHistoryViewModel`)
- `Sources/Models/ClaimModel+UI.swift` — `ClaimModel: @retroactive TrackingViewNameProtocol` and
  `ClaimStatus.pillColor`

## Dependencies
- hCore, hCoreUI, ClaimsCore, ChatCore (via Project.swift). File-level: AppStateContainer, Kingfisher, Photos.
- Depended on by: App (`ClaimDetailView` from navigation, deep links and push), HomeUI (`ClaimsCard`), ProfileUI
  (`ClaimsCard`, `ClaimHistoryScreen`, `ClaimDetailView`), SubmitClaimChat (`FilesGridView`, `FileGridViewModel`,
  `FileUrlModel`)
- No test target: the claims tests exercise the store and services and live in ClaimsCoreTests.

## Navigation
- Tapping a card pushes `ClaimModel` on the caller's router; `LoggedInNavigation` maps it to `ClaimDetailView`.
  Deep link `claim-details?id=` and the `OPEN_CLAIM` / `CLAIM_CLOSED` pushes open it too.
- The chat row posts `Notification.Name.openChat`; dismissing a detail whose `showClaimClosedFlow` is set posts
  `Notification.Name.openCrossSell`.

## Gotchas
- ViewModels are co-located with their views (`ClaimDetailViewModel` at the bottom of `ClaimDetailView.swift`,
  and likewise for the files views).
- `ClaimFilesViewModel` and `ClaimDetailView` reach UIKit through `UIApplication.shared.getTopViewController()`
  to toggle the navigation bar and present alerts.
- Polling only: claim details every 5 s while open, active claims every 60 s.
