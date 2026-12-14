import AVFoundation
import Kingfisher
import SwiftUI
import YearInReviewCore
import hCoreUI

/// The current story's media, if it has any, capped to a size that suits the screen
struct StoryMediaView: View {
    let vm: YearInReviewScreenViewModel
    let story: Story
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    var body: some View {
        if let media = story.media {
            StoryMediaContent(
                media: media,
                loops: story.loopMedia,
                isPaused: vm.isPaused,
                maxSize: mediaMaxSize,
                videoPlayer: vm.videoPlayback.player,
                video: media.videoUrl.flatMap { vm.videoPlayback.infos[$0] }
            )
        }
    }

    private var mediaMaxSize: CGSize {
        typealias Size = StoryConstants.MediaSize
        if verticalSizeClass == .compact {
            return CGSize(width: Size.compactHeightMaxWidth, height: Size.compactHeightMaxHeight)
        }
        if horizontalSizeClass == .regular {
            return CGSize(width: Size.regularMaxWidth, height: Size.regularMaxHeight)
        }
        return CGSize(width: CGFloat.infinity, height: CGFloat.infinity)
    }
}

/// Sizes a story's media to fit the proposed size, capped by `maxSize`, keeping its aspect ratio: it takes the whole
/// width and the height that needs, and is narrowed when that height is capped. Until its aspect ratio is known it
/// takes the whole width as a square
private struct StoryMediaLayout: Layout {
    let maxSize: CGSize
    /// Width divided by height of the media, once it has loaded
    let aspectRatio: CGFloat?

    func sizeThatFits(proposal: ProposedViewSize, subviews _: Subviews, cache _: inout ()) -> CGSize {
        var width = min(proposal.width ?? .infinity, maxSize.width)
        var height = min(proposal.height ?? .infinity, maxSize.height)
        if let aspectRatio, width.isFinite {
            height = min(width / aspectRatio, height)
            width = min(height * aspectRatio, width)
        }
        // Only reached with an unbounded proposal and no cap, which the layouts above never offer
        if !width.isFinite {
            width = height.isFinite ? height * (aspectRatio ?? 1) : 0
        }
        if !height.isFinite {
            height = width / (aspectRatio ?? 1)
        }
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal _: ProposedViewSize, subviews: Subviews, cache _: inout ()) {
        subviews.first?.place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(bounds.size))
    }
}

private struct StoryMediaContent: View {
    let media: StoryMedia
    /// Whether a GIF plays on loop, or once and then stays on its last frame. Videos loop through
    /// `StoryVideoPlayback`
    let loops: Bool
    let isPaused: Bool
    let maxSize: CGSize
    /// The shared player a video story shows
    let videoPlayer: AVPlayer
    /// The video's size and first frame, loaded from its asset before the story is shown
    let video: StoryVideoInfo?
    @State private var gifPlayback = GIFPlaybackController()
    /// Reported once the image has loaded, for the media's height
    @State private var imageSize: CGSize?

    var body: some View {
        StoryMediaLayout(maxSize: maxSize, aspectRatio: aspectRatio) {
            // The clear color takes exactly the size the layout gives, so a flexible frame can't grow with the
            // media, and the overlay is kept to it
            Color.clear
                .overlay {
                    switch media {
                    case let .gif(url):
                        KFAnimatedImage(url)
                            .configure { [gifPlayback, loops] imageView in
                                imageView.repeatCount = loops ? .infinite : .once
                                imageView.contentMode = .scaleAspectFit
                                imageView.clipsToBounds = true
                                gifPlayback.imageView = imageView
                            }
                            .onSuccess { result in
                                imageSize = result.image.size
                            }
                            .targetCache(ImageCache.default)
                    case let .image(url):
                        KFImage(url)
                            .placeholder { _ in
                                ProgressView()
                                    .foregroundColor(hTextColor.Opaque.primary)
                                    .environment(\.colorScheme, .light)
                            }
                            .onSuccess { result in
                                imageSize = result.image.size
                            }
                            .targetCache(ImageCache.default)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                    case .video:
                        // The player's layer draws nothing until it has decoded a frame, so the first frame sits
                        // behind it meanwhile. Both fit the same frame, so the video covers it exactly
                        ZStack {
                            if let poster = video?.poster {
                                Image(uiImage: poster)
                                    .resizable()
                                    .aspectRatio(contentMode: .fit)
                                    .accessibilityHidden(true)
                            }
                            StoryVideoPlayer(player: videoPlayer)
                        }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: .cornerRadiusXL))
                .accessibilityHidden(true)
        }
        .contentShape(Rectangle())
        .onChange(of: isPaused) { _, isPaused in
            gifPlayback.setPaused(isPaused)
        }
    }

    private var aspectRatio: CGFloat? {
        guard let mediaSize = imageSize ?? video?.size, mediaSize.width > 0, mediaSize.height > 0 else {
            return nil
        }
        return mediaSize.width / mediaSize.height
    }
}

/// Holds the image view behind `KFAnimatedImage`, whose `configure` block only runs when the view is created,
/// so playback can be stopped and resumed later on.
@MainActor
private final class GIFPlaybackController {
    weak var imageView: AnimatedImageView?

    func setPaused(_ isPaused: Bool) {
        if isPaused {
            imageView?.stopAnimating()
        } else {
            imageView?.startAnimating()
        }
    }
}
