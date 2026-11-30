import AuthenticationCore
import Foundation
@preconcurrency import HedvigShared
import hCore
import hGraphQL

@MainActor
final class PublicImportantMessagesClientOctopus: PublicImportantMessagesClient {
    @Inject private var graph: IosGraphHolder

    func getMessages() async throws -> [PublicImportantMessage] {
        try await kotlinRead { graph.publicImportantMessagesService().messages() }
            .map(PublicImportantMessage.init(item:))
    }
}

extension PublicImportantMessage {
    init(item: PublicImportantMessageItem) {
        let severity: Severity
        switch item.severity {
        case .info: severity = .info
        case .error: severity = .error
        default: severity = .warning
        }
        // The shared Kotlin read only passes http and https links, which is all a SafariView takes.
        let link = item.link.flatMap { link in
            URL(string: link.url).map { Link(url: $0, text: link.buttonText) }
        }
        self.init(id: item.id, message: item.message, severity: severity, link: link)
    }
}
