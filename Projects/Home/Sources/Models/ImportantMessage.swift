import Foundation

public struct ImportantMessage: Codable, Equatable, Sendable {
    let id: String
    let message: String
    let linkInfo: LinkInfo?
    let severity: ImportantMessageSeverity

    public init(id: String, message: String, linkInfo: LinkInfo?, severity: ImportantMessageSeverity) {
        self.id = id
        self.message = message
        self.linkInfo = linkInfo
        self.severity = severity
    }

    /// A message persisted by an app version without severity has no `severity` key, so it decodes as `.warning`.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        message = try container.decode(String.self, forKey: .message)
        linkInfo = try container.decodeIfPresent(LinkInfo.self, forKey: .linkInfo)
        severity = try container.decodeIfPresent(ImportantMessageSeverity.self, forKey: .severity) ?? .warning
    }

    public struct LinkInfo: Codable, Equatable, Sendable {
        let link: URL
        let text: String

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
