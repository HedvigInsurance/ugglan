import Foundation

public struct ImportantMessage: Codable, Equatable, Sendable {
    public let id: String
    public let message: String
    public let linkInfo: LinkInfo?
    public let severity: ImportantMessageSeverity

    public init(id: String, message: String, linkInfo: LinkInfo?, severity: ImportantMessageSeverity) {
        self.id = id
        self.message = message
        self.linkInfo = linkInfo
        self.severity = severity
    }

    public struct LinkInfo: Codable, Equatable, Sendable {
        public let link: URL
        public let text: String

        public init(link: URL, text: String) {
            self.link = link
            self.text = text
        }
    }
}

public enum ImportantMessageSeverity: String, Codable, Sendable {
    case info
    case warning
    case error

    /// Maps the `ImportantMessageSeverity` GraphQL enum value; anything unknown is treated as `.warning`.
    public init(graphQLValue: String) {
        switch graphQLValue {
        case "INFO": self = .info
        case "ERROR": self = .error
        default: self = .warning
        }
    }
}
