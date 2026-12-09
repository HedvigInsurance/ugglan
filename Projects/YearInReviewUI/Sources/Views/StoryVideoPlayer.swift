import AVKit
import SwiftUI

/// Shows the shared story player, without controls, fitting the video in whatever frame it is given. Playback,
/// looping and pausing are handled by `StoryVideoPlayback`; this only attaches a layer to its player.
struct StoryVideoPlayer: UIViewRepresentable {
    let player: AVPlayer

    func makeUIView(context _: Context) -> StoryVideoPlayerView {
        StoryVideoPlayerView(player: player)
    }

    func updateUIView(_ view: StoryVideoPlayerView, context _: Context) {
        view.playerLayer?.player = player
    }
}

final class StoryVideoPlayerView: UIView {
    override static var layerClass: AnyClass { AVPlayerLayer.self }

    var playerLayer: AVPlayerLayer? { layer as? AVPlayerLayer }

    init(player: AVPlayer) {
        super.init(frame: .zero)
        playerLayer?.player = player
        playerLayer?.videoGravity = .resizeAspect
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}
