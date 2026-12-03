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

    /// Delays between the steps that reveal a story's content
    enum Reveal {
        /// Short, so a newly switched-to story doesn't sit blank
        static let titleDelay: TimeInterval = 0.2
        /// After the title
        static let mediaDelay: TimeInterval = 0.6
        /// After the media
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

    /// Upper bounds for a story's media, so it doesn't grow huge on larger screens. iPhone in portrait has none:
    /// the media takes the full section width, inside its horizontal padding, and as much height as that needs
    enum MediaSize {
        /// iPad: kept to a readable size instead of stretching over the whole screen
        static let regularMaxWidth: CGFloat = 500
        static let regularMaxHeight: CGFloat = 500
        /// Landscape: the media sits next to the text, so it shares the width with it
        static let compactHeightMaxWidth: CGFloat = 250
        static let compactHeightMaxHeight: CGFloat = 250
        /// Assumed until the video reports its size, so a portrait story video lays out without a jump
        static let videoPlaceholderAspectRatio = CGSize(width: 9, height: 16)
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
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .contentShape(Rectangle())
                }
            }
            .hFormAttachToBottom {
                if verticalSizeClass != .compact {
                    hSection {
                        StoryButtonsView(vm: vm)
                            .id(vm.currentIndex)
                    }
                    .onGeometryChange(for: CGFloat.self, of: \.size.height) { height in
                        vm.bottomAttachedHeight = height
                    }
                }
            }
            .sectionContainerStyle(.transparent)
            .hFormContentPosition(.center)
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
/// The story's label, media and description, stacked top to bottom. In landscape the media sits on the right,
/// with the label and description on the left
private struct StoryContentView: View {
    let vm: StoriesScreenViewModel
    /// The form's visible height, so the portrait layout can keep the title and description on screen
    let formHeight: CGFloat
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    var body: some View {
        Group {
            if verticalSizeClass == .compact {
                VStack(alignment: .leading, spacing: .padding8) {
                    title
                    HStack(alignment: .top, spacing: .padding16) {
                        StoryMediaView(vm: vm)
                        VStack(alignment: .leading, spacing: .padding8) {
                            description
                            Spacer()
                            StoryButtonsView(vm: vm)
                                .id(vm.currentIndex)
                        }
                    }
                }
            } else {
                StoryPortraitLayout(availableHeight: portraitAvailableHeight, spacing: .padding8) {
                    title
                    StoryMediaView(vm: vm)
                        .layoutValue(key: StoryMediaRole.self, value: true)
                    description
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, .padding16)
    }

    /// What the form leaves for the content once its own vertical padding and the button attached below are taken
    private var portraitAvailableHeight: CGFloat {
        formHeight - 2 * .padding16 - vm.bottomAttachedHeight - StoryConstants.formBottomPadding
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

/// Title, media and description top to bottom. The texts take the height they need and the media, centered,
/// gets what is left of `availableHeight`, so the title and description stay on screen however tall the media is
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
            MaxSizeLayout(maxSize: mediaMaxSize) {
                StoryMediaContent(media: media, isPaused: vm.isPaused)
                    .opacity(vm.reveal.media ? 1 : 0)
            }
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

/// Caps the size offered to its content, but unlike `.frame(maxWidth:maxHeight:)` takes only the size the content
/// ends up using, so an aspect-fit image doesn't leave empty space up to the maximum height
private struct MaxSizeLayout: Layout {
    let maxSize: CGSize

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        subviews.first?.sizeThatFits(clamped(proposal)) ?? .zero
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) {
        subviews.first?
            .place(
                at: CGPoint(x: bounds.midX, y: bounds.midY),
                anchor: .center,
                proposal: clamped(proposal)
            )
    }

    private func clamped(_ proposal: ProposedViewSize) -> ProposedViewSize {
        ProposedViewSize(
            width: clamp(proposal.width, to: maxSize.width),
            height: clamp(proposal.height, to: maxSize.height)
        )
    }

    private func clamp(_ value: CGFloat?, to max: CGFloat) -> CGFloat? {
        guard let value else { return max.isFinite ? max : nil }
        return min(value, max)
    }
}

private struct StoryMediaContent: View {
    let media: StoryMedia
    let isPaused: Bool
    @State private var gifPlayback = GIFPlaybackController()
    /// Reported by the player once the video's dimensions are known, so the frame fits the video like an image
    @State private var videoSize: CGSize?

    var body: some View {
        Group {
            switch media {
            case let .gif(url):
                KFAnimatedImage(url)
                    .configure { [gifPlayback] imageView in
                        gifPlayback.imageView = imageView
                    }
                    .targetCache(ImageCache.default)
                    .aspectRatio(contentMode: .fit)
                    .accessibilityHidden(true)
            case let .image(url):
                KFImage(url)
                    .placeholder { _ in
                        ProgressView()
                            .foregroundColor(hTextColor.Opaque.primary)
                            .environment(\.colorScheme, .light)
                    }
                    .targetCache(ImageCache.default)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .cornerRadius(.padding16)
                    .accessibilityHidden(true)
            case let .video(url):
                StoryVideoPlayer(url: url, isPaused: isPaused) { size in
                    videoSize = size
                }
                .aspectRatio(videoSize ?? StoryConstants.MediaSize.videoPlaceholderAspectRatio, contentMode: .fit)
                .cornerRadius(.padding16)
                .accessibilityHidden(true)
            }
        }
        // Takes only the fitted size, so media narrower than the available width is centered in portrait and the
        // description follows right after it in landscape, with no gap for an odd aspect ratio
        .contentShape(Rectangle())
        .onChange(of: isPaused) { _, isPaused in
            gifPlayback.setPaused(isPaused)
        }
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
/// Has no size of its own: `onVideoSizeChange` reports the video's dimensions so the caller can fit it.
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
