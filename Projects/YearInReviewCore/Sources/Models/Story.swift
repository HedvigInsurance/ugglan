import Foundation
import hCore

public struct Story: Codable, Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let description: String
    /// Nil for stories without a file, like the one showing how long the member has been insured
    public let media: StoryMedia?
    /// Whether a GIF or video plays on loop; when false it plays once and stops on its last frame
    public let loopMedia: Bool
    public let action: StoryAction?

    public init(
        id: String,
        title: String,
        description: String,
        fileUrl: URL?,
        loopMedia: Bool = false,
        action: StoryAction? = nil
    ) {
        self.id = id
        self.title = title
        self.description = description
        self.media = fileUrl.map { StoryMedia(url: $0) }
        self.loopMedia = loopMedia
        self.action = action
    }
}

/// The stories handed to `YearInReviewScreen` when it is presented. An array is not `Identifiable`, which
/// `modally(item:)` requires
public struct YearInReviewStories: Identifiable, Equatable {
    public let id: String
    public let stories: [Story]

    public init(stories: [Story]) {
        id = stories.map(\.id).joined(separator: ",")
        self.stories = stories
    }
}

/// A link a story can offer, like opening a page in the app
public struct StoryAction: Codable, Equatable, Sendable {
    public let title: String
    public let url: URL

    public init(title: String, url: URL) {
        self.title = title
        self.url = url
    }
}

/// The file attached to a story; the kind is taken from the file extension
public enum StoryMedia: Codable, Equatable, Sendable {
    case image(URL)
    case gif(URL)
    case video(URL)

    init(url: URL) {
        let mimeType = MimeType.findBy(mimeType: url.mimeType)
        if mimeType == .GIF {
            self = .gif(url)
        } else if mimeType.isVideo {
            self = .video(url)
        } else {
            self = .image(url)
        }
    }

    /// The video's URL, for a video story
    public var videoUrl: URL? {
        if case let .video(url) = self { return url }
        return nil
    }

    /// Images and GIFs can be prefetched into the image cache; videos go through `StoryVideoCache`
    public var prefetchableUrl: URL? {
        switch self {
        case let .image(url), let .gif(url): return url
        case .video: return nil
        }
    }
}
