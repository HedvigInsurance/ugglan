# AuthenticationCore

Auth domain layer: protocols, the `AuthenticationService` wrapper, shared state (`OTPState`, `SEBankIDState`), and the route type. UI-free; depends only on `hCore`.

## Key Files
- `Sources/Service/AuthenticationClient.swift` — `AuthenticationClient`, `AuthorizationCodeClient`, `AuthorizationCodeCreationOutput`, `ObserveStatusResponseType`.
- `Sources/Service/AuthenticationService.swift` — `AuthenticationService` (`@MainActor`, `@Inject var client: AuthenticationClient`).
- `Sources/OTP/OTPState.swift` — Shared `@Observable` state for the OTP flow; referenced by both the protocol and the UI views.
- `Sources/SEBankID/SEBankIDState.swift` — Thin model (`autoStartToken`).

## Dependencies
- `hCore`
- Octopus impl (`AuthenticationClientAuthLib`) lives in `Projects/App/Sources/Service/OctopusClientsImplementation/`.

## Consumers
- `AuthenticationUI` (views + navigation built on top)
- `App` (DI registration, Octopus impl, login flow)
- `ProfileUI` (uses `OTPState` for the legal/email contact screen)

## Gotchas
- `OTPState` is not `@MainActor`, unlike most VMs in the project. It's intentionally shared via `@Environment` across OTP screens.
