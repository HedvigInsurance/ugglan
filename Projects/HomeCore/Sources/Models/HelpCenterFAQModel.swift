import Environment
import Foundation

public struct HelpCenterFAQModel: Codable, Equatable, Hashable, Sendable {
    public let topics: [FaqTopic]
    public let commonQuestions: [FAQModel]

    public init(topics: [FaqTopic], commonQuestions: [FAQModel]) {
        self.topics = topics
        self.commonQuestions = commonQuestions
    }
}

public struct FaqTopic: Codable, Equatable, Hashable, Sendable, Identifiable {
    public let id: String
    public let title: String
    public let commonQuestions: [FAQModel]
    public let allQuestions: [FAQModel]

    public init(id: String, title: String, commonQuestions: [FAQModel], allQuestions: [FAQModel]) {
        self.id = id
        self.title = title
        self.commonQuestions = commonQuestions
        self.allQuestions = allQuestions
    }
}

public struct FAQModel: Codable, Equatable, Hashable, Sendable, Identifiable {
    public let id: String
    public let question: String
    public let answer: String

    public init(
        id: String,
        question: String,
        answer: String
    ) {
        self.id = id
        var answer = answer
        if Environment.staging == Environment.current {
            answer =
                answer
                .replacingOccurrences(
                    of: Environment.production.webBaseURL.host!,
                    with: Environment.staging.webBaseURL.host!
                )
            answer = answer.replacingOccurrences(
                of: Environment.production.deepLinkUrl.host!,
                with: Environment.staging.deepLinkUrl.host!
            )
        }
        self.question = question
        self.answer = answer
    }
}
