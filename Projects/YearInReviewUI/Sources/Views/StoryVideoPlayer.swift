import AVKit
import SwiftUI

/// Plays a story's video muted and looping forever, without controls, and pauses it while the story is held.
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
    private let player: AVQueuePlayer
    /// Keeps re-queueing the item so the video loops seamlessly; released together with the view
    private let looper: AVPlayerLooper
    private var sizeObservation: NSKeyValueObservation?
    private var isPaused = false
    /// Playback waits for the audio session category, which is set off the main thread
    private var isAudioSessionConfigured = false

    override static var layerClass: AnyClass { AVPlayerLayer.self }

    init(url: URL, onVideoSizeChange: @escaping @MainActor (CGSize) -> Void) {
        let item = AVPlayerItem(url: url)
        player = AVQueuePlayer()
        looper = AVPlayerLooper(player: player, templateItem: item)
        super.init(frame: .zero)
        player.isMuted = true
        let playerLayer = layer as? AVPlayerLayer
        playerLayer?.player = player
        playerLayer?.videoGravity = .resizeAspect
        // `presentationSize` is zero until the item is ready to play and already accounts for the track's
        // rotation, so it is the size the video is actually shown at. The looper plays copies of the template
        // item and swaps them as it loops, so observe through the player's current item rather than the template
        sizeObservation = player.observe(\.currentItem?.presentationSize, options: [.initial, .new]) { player, _ in
            guard let size = player.currentItem?.presentationSize, size.width > 0, size.height > 0 else { return }
            Task { @MainActor in
                onVideoSizeChange(size)
            }
        }
        // Even muted, a playing AVPlayer activates the audio session, which with the default category stops the
        // member's own music. Set before playback starts so it mixes in instead. Setting it can block while the
        // session is active, so do it off the main thread and start playing once it is set
        Task { [weak self] in
            await Task.detached(priority: .userInitiated) {
                try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: .mixWithOthers)
            }
            .value
            guard let self else { return }
            isAudioSessionConfigured = true
            if !isPaused {
                player.play()
            }
        }
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setPaused(_ isPaused: Bool) {
        self.isPaused = isPaused
        guard isAudioSessionConfigured else { return }
        if isPaused {
            player.pause()
        } else {
            player.play()
        }
    }
}
