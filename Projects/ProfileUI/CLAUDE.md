# ProfileUI

SwiftUI screens built on `ProfileCore`. Provides the user profile screen with access to personal info editing, app settings (language, notifications, email preferences), EuroBonus/SAS integration, travel certificates, insurance evidence, claim history, app info, and account deletion.

## Architecture
- **Pattern**: `ProfileStore` (ProfileCore) is an `@PersistableStore`-backed `AppStore` exposing `partnerData`, `memberDetails`, `pushNotificationStatus`, `hasTravelCertificates`, `canCreateInsuranceEvidence`, etc. as observable properties. Views observe via `@AppObservedObject`. Async API methods (`fetchProfileState`, `fetchMemberDetails`, `updateLanguage`) live on the store directly.
- **ViewModels** layered on top: `DeleteAccountViewModel`, `MyInfoViewModel`, `MemberSubscriptionPreferenceViewModel` (all `@MainActor @Observable class`). They access the store via `@AppState` and use `ProfileService` directly for writes that don't belong in the store.
- **Key services**: `ProfileClient`, the `ProfileService` logging wrapper and `ProfileClientDemo` live in ProfileCore.
- **Data flow**: `ProfileView.task` calls `await store.fetchProfileState()`. The store calls `profileService.getProfileState()` and assigns the results onto its observable properties; the view re-renders automatically. `MyInfoViewModel.save()` calls `ProfileService` directly and then triggers `HomeStore.fetchMemberState()` to keep both stores in sync.

## Key Files
- **Entry point**: `Views/Screens/Profile/Profile.swift` -- `ProfileView`
- **Store, models, services**: in ProfileCore (`ProfileStore`, `PartnerData`, `MemberDetails`, `MyInfoSaveError`, `ProfileClient`, `ProfileService`, `ProfileClientDemo`)
- **Navigation**: `Navigation/ProfileNavigation.swift` -- `ProfileNavigationViewModel`, `ProfileNavigation` view, `ProfileRouterType`, `ProfileRouterTypeWithHiddenBottomBar`, `ProfileRedirectType`, `ProfileDetentType`
- **My Info**: `Views/Screens/MyInfo/MyInfoView.swift` -- `MyInfoView`, `MyInfoViewModel`
- **Settings**: `Views/Screens/SettingsScreen/SettingsView.swift`, `MemberSubscriptionPreferenceView.swift`
- **Delete account**: `Views/Screens/DeleteAccount/DeleteAccountView.swift`, `DeleteAccountViewModel.swift`, `DeleteRequestLoadingView.swift`
- **EuroBonus**: `Views/Screens/EuroBonus/EuroBonusView.swift`, `ChangeEuroBonusView.swift`, `EuroBonusNavigation.swift`
- **Certificates**: `Views/Screens/Certificates/CertificatesScreen.swift`
- **Email preferences**: `Views/Screens/EmailPreferences/EmailPreferencesConfirmView.swift`
- **App info**: `Views/Screens/AppInfo/AppInfoView.swift`
- **Components**: `Views/Components/NotificationsCardView.swift`, `ProfileRow.swift`, `ProfileRowType.swift`

## Dependencies
- **Imports**: hCore, hCoreUI, ProfileCore, HomeCore, HomeUI, ClaimsCore, ClaimsUI, ContractsCore, TravelCertificateUI, Market, Authentication, InsuranceEvidence (via Project.swift). Also uses Apollo and AppStateContainer at the file level.
- **Depended on by**: App (`ProfileNavigation`, `MyInfoView`, delete-account screens, `EuroBonusNavigation`), Onboarding (`AnalyticsConsentScreen`).
- **Tests**: ViewModel tests (`DeleteAccountViewModel`, `MyInfoViewModel`, `MemberSubscriptionPreferenceViewModel`) live here and compile ProfileCore's `MockData.swift` through `sharedTestSources`.
- `Models/Localization.Locale+Legal.swift` (privacy-policy URLs) stays here since only the legal screens read it.

## Navigation
- **Routes defined here**:
  - `ProfileRouterType`: `.myInfo`, `.appInfo`, `.settings`, `.euroBonus`, `.certificates`, `.claimHistory`, `.travelCertificates`
  - `ProfileRouterTypeWithHiddenBottomBar`: `.claimsCard(claim:)` -- pushes claim detail with bottom bar hidden
  - `ProfileRedirectType`: `.deleteAccount`, `.deleteRequestLoading`, `.pickLanguage`, `.travelCertificate` -- for modals/detents managed by the parent
  - `ProfileDetentType`: `.profile`, `.languagePicker`, `.emailPreferences` -- for tracking
- **Entry from other modules**: Profile is a root tab in the main tab bar (configured in App). `ProfileNavigation` is the top-level navigation container.
- **Navigation style**: Uses legacy `RouterHost + Router` pattern. `ProfileNavigationViewModel` owns `profileRouter` and manages modal/detent presentations for delete account, language picker, insurance evidence, and delete request flows.

## Gotchas
- `MyInfoViewModel` uses `ProfileService` directly (not through the store) for the update operation, then updates `ProfileStore` and triggers `HomeStore.fetchMemberState()` to sync state. This creates a split write path.
- `ProfileStore.init()` launches a `Task` to check push notification settings and assigns the result to a observable property -- a side effect in the store initializer that views subscribing to `pushNotificationStatus` will pick up automatically.
- `DeleteAccountViewModel` reads from `ClaimsStore` and `ContractStore` (from other modules) to determine if the user has active claims/contracts before allowing deletion.
- `SettingsView` and `DeleteRequestLoadingView` use hCore's `DeleteAccountStatus` directly for persisting delete request state, bypassing the store pattern.
- Neither Profile module links hGraphQL. Anything it needs from the network layer goes through `ProfileClient` (e.g. `getDeviceIdentifier()` for the app info screen), implemented in App's `ProfileClientOctopus`.
