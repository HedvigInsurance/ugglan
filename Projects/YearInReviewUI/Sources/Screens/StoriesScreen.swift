import AVKit
import Kingfisher
import SwiftUI
import YearInReviewCore
import hCore
import hCoreUI

// MARK: - Constants
enum StoryConstants {
    static let storyDuration: TimeInterval = 10
    /// How often the progress bar advances and a paused sleep checks whether it may continue
    static let tickInterval: TimeInterval = 0.05
    /// Touches shorter than this are taps that switch story, longer ones are holds that only pause
    static let tapThreshold: TimeInterval = 0.2
    /// How long a progress bar takes to fill up or empty when switching story
    static let barTransitionDuration: TimeInterval = 0.15

    /// Delays between the steps that reveal a story's content, top to bottom
    enum Reveal {
        /// Short, so a newly switched-to story doesn't sit blank
        static let mediaDelay: TimeInterval = 0.2
        /// After the media
        static let titleDelay: TimeInterval = 0.6
        /// After the title
        static let descriptionDelay: TimeInterval = 0.8
        /// After the description, so it has been read a bit before the action shows up
        static let actionDelay: TimeInterval = 1
    }

    /// Before switching story, the content fades out step by step in the reverse order it was revealed
    enum ContentFadeOut {
        /// How long each step takes to fade out
        static let duration: TimeInterval = 0.15
        /// Delay between one step starting to fade out and the next one
        static let stepDelay: TimeInterval = 0.05
    }

    /// What `hForm` adds below its bottom-attached view, which the portrait content has to leave room for too
    static let formBottomPadding: CGFloat = .padding16

    /// The least the media keeps from the screen's sides in portrait, where it ignores the section padding
    static let portraitHorizontalPadding: CGFloat = .padding16

    /// Upper bounds for a story's media, so it doesn't grow huge on larger screens. iPhone in portrait has none:
    /// the media takes the full screen width inside `portraitHorizontalPadding`, and the height the texts leave over
    enum MediaSize {
        /// iPad: kept to a readable size instead of stretching over the whole screen
        static let regularMaxWidth: CGFloat = 500
        static let regularMaxHeight: CGFloat = 500
        /// Landscape: the media sits next to the text, so it shares the width with it
        static let compactHeightMaxWidth: CGFloat = 250
        static let compactHeightMaxHeight: CGFloat = 250
    }
}

// MARK: - Main Screen
/// Plays the stories it is given. `YearInReviewStore` fetches them, and the screen is only presented when there
/// is at least one, so it never loads or shows an empty state itself
public struct StoriesScreen: View {
    @State private var vm: StoriesScreenViewModel
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    public init(stories: [Story]) {
        self._vm = State(wrappedValue: StoriesScreenViewModel(stories: stories))
    }

    public var body: some View {
        GeometryReader { proxy in
            hForm {
                hSection {
                    StoryContentView(vm: vm, formHeight: proxy.size.height)
                        .id(vm.currentIndex)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                        .contentShape(Rectangle())
                }
                // In portrait the media only keeps its own smaller padding, so the texts add the section
                // padding back themselves
                .hWithoutHorizontalPadding(verticalSizeClass == .compact ? .none : .section)
            }
            .hFormAttachToBottom {
                if verticalSizeClass != .compact {
                    hSection {
                        StoryButtonsView(vm: vm)
                            .id(vm.currentIndex)
                    }
                    // Measured together with the button, so the content above leaves room for it too
                    .padding(.top, .padding16)
                    .onGeometryChange(for: CGFloat.self, of: \.size.height) { height in
                        vm.bottomAttachedHeight = height
                    }
                }
            }
            .sectionContainerStyle(.transparent)
            .hFormContentPosition(.top)
            // Simultaneous so the touch is not held back until the hForm scroll view's pan gesture fails,
            // which would only deliver it on finger up and make pausing on hold impossible
            .simultaneousGesture(touchGesture(midX: proxy.frame(in: .global).midX))
            .toolbar {
                ToolbarItem(placement: .principal) {
                    StoryProgressBar(vm: vm)
                        .frame(width: max(proxy.size.width - 100, 0))
                        .padding(.leading, .padding8)
                }
            }
        }
        // Restarted for every story and cancelled when the screen goes away
        .task(id: vm.currentIndex) {
            await vm.playCurrentStory()
        }
    }

    /// In the global coordinate space so touches can be compared with the action button's frame
    private func touchGesture(midX: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .onChanged { gesture in
                // The gesture is simultaneous, so a tap on the action button would otherwise also switch story
                guard !vm.isOnActionButton(gesture.startLocation) else { return }
                vm.touchBegan()
            }
            .onEnded { gesture in
                guard !vm.isOnActionButton(gesture.startLocation) else { return }
                vm.touchEnded(isOnLeadingHalf: gesture.location.x < midX)
            }
    }
}

// MARK: - Progress Bar
private struct StoryProgressBar: View {
    let vm: StoriesScreenViewModel

    var body: some View {
        HStack(spacing: .padding4) {
            ForEach(vm.stories.indices, id: \.self) { index in
                ProgressView(value: vm.barProgress[index])
                    .progressViewStyle(hProgressViewStyle())
            }
        }
    }
}

// MARK: - Content
/// The story's media, title and description, stacked top to bottom. In landscape the media sits on the left,
/// with the title and description next to it
private struct StoryContentView: View {
    let vm: StoriesScreenViewModel
    /// The form's visible height, so the portrait layout can keep the title and description on screen
    let formHeight: CGFloat
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    var body: some View {
        Group {
            if verticalSizeClass == .compact {
                HStack(alignment: .top, spacing: .padding16) {
                    StoryMediaView(vm: vm)
                    VStack(alignment: .leading, spacing: .padding8) {
                        texts
                        Spacer()
                        StoryButtonsView(vm: vm)
                            .id(vm.currentIndex)
                    }
                }
            } else {
                StoryPortraitLayout(availableHeight: portraitAvailableHeight, spacing: .padding16) {
                    StoryMediaView(vm: vm)
                        .padding(.horizontal, StoryConstants.portraitHorizontalPadding)
                        .layoutValue(key: StoryMediaRole.self, value: true)
                    texts
                        .withSectionPadding()
                        // The section's own padding is turned off above, so it is only skipped for the media
                        .hWithoutHorizontalPadding(.none)
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    /// What the form leaves for the content once the button attached below is taken
    private var portraitAvailableHeight: CGFloat {
        formHeight - vm.bottomAttachedHeight - StoryConstants.formBottomPadding
    }

    /// Title directly followed by the description, with no spacing between the two
    private var texts: some View {
        VStack(alignment: .leading, spacing: 0) {
            title
            description
        }
    }

    private var title: some View {
        hText(vm.currentStory.title, style: .body1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .opacity(vm.reveal.title ? 1 : 0)
    }

    private var description: some View {
        MarkdownView(
            config: .init(
                text: vm.currentStory.description,
                fontStyle: .body1,
                color: hTextColor.Opaque.secondary,
                linkColor: hTextColor.Opaque.primary,
                linkUnderlineStyle: .single,
                isSelectable: false,
                boldFont: Fonts.fontFor(style: .body1),
                boldColor: hTextColor.Opaque.primary
            ) { url in
                NotificationCenter.default.post(name: .openDeepLink, object: url)
            }
        )
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .opacity(vm.reveal.description ? 1 : 0)
    }
}

/// Marks the media in `StoryPortraitLayout`, which sizes it to the height the texts leave over
private struct StoryMediaRole: LayoutValueKey {
    static let defaultValue = false
}

/// Media, title and description top to bottom. The texts take the height they need and the media, centered,
/// gets what is left of `availableHeight`, so the title and description stay on screen however tall the media is.
/// The media is scaled down to fit that height, keeping its aspect ratio
private struct StoryPortraitLayout: Layout {
    let availableHeight: CGFloat
    let spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions().width
        let sizes = sizes(fitting: width, subviews: subviews)
        let height = sizes.reduce(0) { $0 + $1.height } + totalSpacing(for: subviews)
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal _: ProposedViewSize, subviews: Subviews, cache _: inout ()) {
        var y = bounds.minY
        for (subview, size) in zip(subviews, sizes(fitting: bounds.width, subviews: subviews)) {
            if subview[StoryMediaRole.self] {
                subview.place(at: CGPoint(x: bounds.midX, y: y), anchor: .top, proposal: ProposedViewSize(size))
            } else {
                subview.place(at: CGPoint(x: bounds.minX, y: y), anchor: .topLeading, proposal: ProposedViewSize(size))
            }
            y += size.height + spacing
        }
    }

    private func sizes(fitting width: CGFloat, subviews: Subviews) -> [CGSize] {
        let textProposal = ProposedViewSize(width: width, height: nil)
        var sizes = subviews.map { $0[StoryMediaRole.self] ? .zero : $0.sizeThatFits(textProposal) }
        let textHeight = sizes.reduce(0) { $0 + $1.height }
        let mediaMaxHeight = max(availableHeight - textHeight - totalSpacing(for: subviews), 0)
        for index in subviews.indices where subviews[index][StoryMediaRole.self] {
            sizes[index] = subviews[index].sizeThatFits(ProposedViewSize(width: width, height: mediaMaxHeight))
        }
        return sizes
    }

    private func totalSpacing(for subviews: Subviews) -> CGFloat {
        spacing * CGFloat(max(subviews.count - 1, 0))
    }
}

// MARK: - Action
private struct StoryActionButton: View {
    @State private var isLoading = false
    let vm: StoriesScreenViewModel
    let action: StoryAction

    var body: some View {
        hButton(.large, .primary, content: .init(title: action.title)) {
            isLoading = true
            await vm.open(action)
            isLoading = false
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: CGRect.self) { proxy in
            proxy.frame(in: .global)
        } action: { frame in
            vm.actionButtonFrame = frame
        }
        .hButtonIsLoading(isLoading)
        .disabled(isLoading)
    }
}

// MARK: - Buttons
private struct StoryButtonsView: View {
    let vm: StoriesScreenViewModel

    var body: some View {
        // Laid out from the start so the content above keeps its size, but neither tappable nor read out until
        // it is revealed
        if let action = vm.currentStory.action {
            StoryActionButton(vm: vm, action: action)
                .opacity(vm.reveal.action ? 1 : 0)
                .allowsHitTesting(vm.reveal.action)
                .accessibilityHidden(!vm.reveal.action)
        }
    }
}

// MARK: - Media
private struct StoryMediaView: View {
    let vm: StoriesScreenViewModel
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    var body: some View {
        if let media = vm.currentStory.media {
            StoryMediaContent(media: media, isPaused: vm.isPaused, maxSize: mediaMaxSize)
                .opacity(vm.reveal.media ? 1 : 0)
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

/// Sizes a story's media to fit the proposed size, capped by `maxSize`, keeping its aspect ratio: it takes the
/// whole width and the height that needs, and is scaled down when the texts leave it less height. Until its aspect
/// ratio is known it takes the whole width as a square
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
    let isPaused: Bool
    let maxSize: CGSize
    @State private var gifPlayback = GIFPlaybackController()
    /// Reported once the image has loaded or the player knows the video's dimensions, for the media's height
    @State private var mediaSize: CGSize?

    var body: some View {
        StoryMediaLayout(maxSize: maxSize, aspectRatio: aspectRatio) {
            // The clear color takes exactly the size the layout gives, so a flexible frame can't grow with the
            // media, and the overlay is kept to it
            Color.clear
                .overlay {
                    switch media {
                    case let .gif(url):
                        KFAnimatedImage(url)
                            .configure { [gifPlayback] imageView in
                                imageView.contentMode = .scaleAspectFit
                                imageView.clipsToBounds = true
                                gifPlayback.imageView = imageView
                            }
                            .onSuccess { result in
                                mediaSize = result.image.size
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
                                mediaSize = result.image.size
                            }
                            .targetCache(ImageCache.default)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                    case let .video(url):
                        StoryVideoPlayer(url: url, isPaused: isPaused) { size in
                            mediaSize = size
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
        guard let mediaSize, mediaSize.width > 0, mediaSize.height > 0 else { return nil }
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

/// Plays a story's video muted and once through, without controls, and pauses it while the story is held.
/// Fits the video in whatever frame it is given; `onVideoSizeChange` reports the video's dimensions so
/// the caller can size that frame.
private struct StoryVideoPlayer: UIViewRepresentable {
    let url: URL
    let isPaused: Bool
    let onVideoSizeChange: @MainActor (CGSize) -> Void

    func makeUIView(context _: Context) -> StoryVideoPlayerView {
        StoryVideoPlayerView(url: url, onVideoSizeChange: onVideoSizeChange)
    }

    func updateUIView(_ view: StoryVideoPlayerView, context _: Context) {
        view.setPaused(isPaused)
    }
}

private final class StoryVideoPlayerView: UIView {
    /// Plays the item once and then stays on its last frame (`actionAtItemEnd` defaults to `.pause`)
    private let player: AVPlayer
    private var sizeObservation: NSKeyValueObservation?

    override static var layerClass: AnyClass { AVPlayerLayer.self }

    init(url: URL, onVideoSizeChange: @escaping @MainActor (CGSize) -> Void) {
        let item = AVPlayerItem(url: url)
        player = AVPlayer(playerItem: item)
        super.init(frame: .zero)
        player.isMuted = true
        let playerLayer = layer as? AVPlayerLayer
        playerLayer?.player = player
        playerLayer?.videoGravity = .resizeAspect
        // `presentationSize` is zero until the item is ready to play and already accounts for the track's
        // rotation, so it is the size the video is actually shown at
        sizeObservation = item.observe(\.presentationSize, options: [.initial, .new]) { item, _ in
            let size = item.presentationSize
            guard size.width > 0, size.height > 0 else { return }
            Task { @MainActor in
                onVideoSizeChange(size)
            }
        }
        // Even muted, a playing AVPlayer activates the audio session, which with the default category stops the
        // member's own music. Set before playback starts, like the login video does, so it mixes in instead
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: .mixWithOthers)
        player.play()
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setPaused(_ isPaused: Bool) {
        if isPaused {
            player.pause()
        } else {
            player.play()
        }
    }
}

// MARK: - Preview
#Preview {
    StoriesScreen(stories: YearInReviewClientDemo.stories)
        .embededInNavigation(tracking: "")
}
