import AuthenticationCore
import AutomaticLog
import UIKit
import hCore

class DefaultURLOpener: URLOpener {
    @Inject private var authorizationCodeClient: AuthorizationCodeClient

    // Opened URLs can carry a credential (BankID autostart token, quote resume links), so the URL is masked.
    @Log(masked: ["url"])
    @discardableResult
    public func open(_ url: URL) async -> Bool {
        let urlToOpen = url.requiresAuthorization ? await urlWithAuthorizationCode(url) : url
        return await UIApplication.shared.open(urlToOpen)
    }

    @Log
    @discardableResult
    public func openWithoutMasking(_ url: URL) async -> Bool {
        let urlToOpen = url.requiresAuthorization ? await urlWithAuthorizationCode(url) : url
        return await UIApplication.shared.open(urlToOpen)
    }

    private func urlWithAuthorizationCode(_ url: URL) async -> URL {
        do {
            let code = try await authorizationCodeClient.getAuthorizationCode().authorizationCode
            if var components = URLComponents(url: url, resolvingAgainstBaseURL: false) {
                var queryItems = components.queryItems ?? []
                queryItems.append(URLQueryItem(name: "authorization_code", value: code))
                components.queryItems = queryItems
                if let authorizedURL = components.url {
                    return authorizedURL
                }
            }
        } catch {
            log.error("Failed to get authorization code", error: error, attributes: nil)
        }
        return url
    }
}
