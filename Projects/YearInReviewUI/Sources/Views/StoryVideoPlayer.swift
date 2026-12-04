import AVKit
import SwiftUI

/// Plays a story's video muted and once through, without controls, and pauses it while the story is held.
/// Fits the video in whatever frame it is given; `onVideoSizeChange` reports the video's dimensions so
/// the caller can size that frame.
struct StoryVideoPlayer: UIViewRepresentable {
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

final class StoryVideoPlayerView: UIView {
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
