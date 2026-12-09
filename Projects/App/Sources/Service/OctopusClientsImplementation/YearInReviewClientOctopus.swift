import Foundation
import YearInReviewCore
import hCore
import hGraphQL

class YearInReviewClientOctopus: YearInReviewClient {
    @Inject private var octopus: hOctopus

    func getStories() async throws -> [Story] {
        let data = try await octopus.client.fetch(query: OctopusGraphQL.YearInReviewQuery())
        // Articles have no id, so their position is used; the order is fixed by the backend
        return data.currentMember.yearInReview.enumerated()
            .map { index, article in
                var action: StoryAction?
                if let articleAction = article.action, let url = URL(string: articleAction.url) {
                    action = StoryAction(title: articleAction.title, url: url)
                }
                return Story(
                    id: String(index),
                    title: article.title,
                    description: article.description,
                    fileUrl: article.fileUrl.flatMap { URL(string: $0) },
                    loopMedia: article.loopMedia,
                    action: action
                )
            }
    }
}
