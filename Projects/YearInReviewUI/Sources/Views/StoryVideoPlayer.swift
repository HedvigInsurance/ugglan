import AVKit
import SwiftUI

/// Plays a story's video muted, without controls, and pauses it while the story is held. Loops forever when `loops`
/// is set, otherwise plays once and stays on the last frame. Fits the video in whatever frame it is given;
/// `onVideoSizeChange` reports the video's dimensions so the caller can size that frame.
struct StoryVideoPlayer: UIViewRepresentable {
    let url: URL
    let loops: Bool
    let isPaused: Bool
    let onVideoSizeChange: @MainActor (CGSize) -> Void

    func makeUIView(context _: Context) -> StoryVideoPlayerView {
        StoryVideoPlayerView(url: url, loops: loops, isPaused: isPaused, onVideoSizeChange: onVideoSizeChange)
    }

    func updateUIView(_ view: StoryVideoPlayerView, context _: Context) {
        view.setPaused(isPaused)
    }
}

final class StoryVideoPlayerView: UIView {
    private let player: AVQueuePlayer
    /// Keeps re-queueing the item so the video loops seamlessly; released together with the view. Nil when the
    /// video plays once
    private let looper: AVPlayerLooper?
    private var readyObservation: NSKeyValueObservation?
    private var isPaused: Bool
    /// Playback waits for the audio session category, which is set off the main thread
    private var isAudioSessionConfigured = false

    override static var layerClass: AnyClass { AVPlayerLayer.self }

    init(url: URL, loops: Bool, isPaused: Bool, onVideoSizeChange: @escaping @MainActor (CGSize) -> Void) {
        let item = AVPlayerItem(url: url)
        if loops {
            player = AVQueuePlayer()
            looper = AVPlayerLooper(player: player, templateItem: item)
        } else {
            player = AVQueuePlayer(items: [item])
            // A queue player removes a finished item by default, which would leave the layer blank
            player.actionAtItemEnd = .pause
            looper = nil
        }
        self.isPaused = isPaused
        super.init(frame: .zero)
        player.isMuted = true
        let playerLayer = layer as? AVPlayerLayer
        playerLayer?.player = player
        playerLayer?.videoGravity = .resizeAspect
        // Reported once the layer has a frame to show, also while paused, so the video is never shown blank.
        // `presentationSize` is known by then and already accounts for the track's rotation. The looper plays
        // copies of the template item and swaps them as it loops, so read it through the player's current item
        readyObservation = playerLayer?
            .observe(\.isReadyForDisplay, options: [.initial, .new]) { [weak player] layer, _ in
                guard layer.isReadyForDisplay, let size = player?.currentItem?.presentationSize,
                    size.width > 0, size.height > 0
                else { return }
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
            if !self.isPaused {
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
