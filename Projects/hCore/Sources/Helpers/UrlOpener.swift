import Foundation
import SwiftUI

@MainActor
public protocol URLOpener {
    @discardableResult
    func open(_ url: URL) async -> Bool
    /// Same as `open(_:)`, but logs the URL unmasked. Only for URLs known to carry no credentials.
    @discardableResult
    func openWithoutMasking(_ url: URL) async -> Bool
}

extension Dependencies {
    public static var urlOpener: URLOpener {
        Dependencies.shared.resolve()
    }
}
