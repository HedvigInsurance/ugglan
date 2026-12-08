# ProfileCore

UI-free data layer for the Profile tab: `ProfileStore`, `MemberDetails`, `PartnerData`, `MyInfoSaveError`, the
`ProfileClient` protocol, the `ProfileService` logging wrapper and `ProfileClientDemo`. Depends only on hCore.

## Key Files
- `Sources/ProfileStore.swift` — `@MainActor @PersistableStore @Observable final class ProfileStore: AppStore`, plus
  `PartnerData` / `PartnerDataSas`. Holds member details, partner (EuroBonus) data, push-notification status and
  snooze date, `hasTravelCertificates`, `canCreateInsuranceEvidence`. Async: `fetchProfileState()`,
  `fetchMemberDetails()`, `updateLanguage()`. `shouldShowNotificationCard` drives the notifications card; `init()`
  starts a `Task` that reads the push-notification settings.
- `Sources/Models/MemberDetails.swift` — `MemberDetails` (`@Loggable`)
- `Sources/Models/MyInfoSaveError.swift` — errors from saving phone/email, also used by Onboarding's phone step
- `Sources/Service/Protocols/ProfileClient.swift` — `ProfileClient`, `ProfileError`, `ChangeEuroBonusError`
- `Sources/Service/ProfileService.swift` — `ProfileService`, wraps the injected client with `@Log` (moved out of the
  misnamed `Service/OctopusImplementation/`)
- `Sources/Service/DemoImplementation/ProfileClientDemo.swift` — `ProfileClientDemo`
- Octopus implementation: `Projects/App/Sources/Service/OctopusClientsImplementation/ProfileClientOctopus.swift`

## Dependencies
- hCore, AppStateContainer, AutomaticLog, UserNotifications
- Depended on by: ProfileUI, Onboarding (`MyInfoSaveError`), App (DI, `ProfileClientOctopus`,
  `OnboardingClientOctopus`, `ProfileStore` in the app delegate and navigation)

## Tests
- `Tests/ProfileStoreTests.swift` in `ProfileDependencySuite`; `Tests/MockData.swift`
  (`MockData.createMockProfileService`) is also compiled into ProfileUITests via `sharedTestSources`.
