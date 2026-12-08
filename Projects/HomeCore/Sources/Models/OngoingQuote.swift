import Foundation
import hCore

public struct OngoingQuote: Identifiable, Equatable {
    public let id: String
    public let title: String
    public let subtitle: String?
    public let monthlyNet: MonetaryAmount?
    public let resumeUrl: URL
    public let pillowImageUrl: URL?

    public init(
        id: String,
        title: String,
        subtitle: String?,
        monthlyNet: MonetaryAmount?,
        resumeUrl: URL,
        pillowImageUrl: URL?
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.monthlyNet = monthlyNet
        self.resumeUrl = resumeUrl
        self.pillowImageUrl = pillowImageUrl
    }

    /// The price when the quote has one, otherwise what the member is buying for.
    public var secondaryText: String? {
        monthlyNet?.formattedAmountPerMonth ?? subtitle
    }
}
