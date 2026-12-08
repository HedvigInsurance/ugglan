import Foundation
import hCore

/// Deflect content: shown in the claim flow and for Home's sick-abroad quick action.
public struct Deflection: Codable, Sendable, Hashable, Identifiable {
    public let id: String
    public let title: String?
    public let content: InfoBlock
    public let partners: [Partner]
    public let infoText: String?
    public let warningText: String?
    public let questions: [DeflectQuestion]
    public let linkOnlyPartners: [LinkOnlyPartner]
    public let buttonTitle: String

    public init(
        title: String?,
        content: InfoBlock,
        partners: [Partner],
        infoText: String?,
        warningText: String?,
        questions: [DeflectQuestion],
        linkOnlyPartners: [LinkOnlyPartner],
        buttonTitle: String,
    ) {
        self.id = UUID().uuidString
        self.title = title
        self.content = content
        self.partners = partners.filter({ $0.imageUrl != nil })
        self.linkOnlyPartners = linkOnlyPartners
        self.infoText = infoText
        self.warningText = warningText
        self.questions = questions
        self.buttonTitle = buttonTitle
    }

    public struct InfoBlock: Codable, Sendable, Hashable {
        public let title: String
        public let description: String

        public init(title: String, description: String) {
            self.title = title
            self.description = description
        }
    }

    public var hasSupportView: Bool {
        linkOnlyPartners.isEmpty
    }
}
