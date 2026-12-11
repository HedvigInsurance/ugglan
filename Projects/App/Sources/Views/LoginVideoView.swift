import AVKit
import Combine
import SwiftUI

struct LoginVideoView: UIViewRepresentable {
    func updateUIView(_: UIView, context _: UIViewRepresentableContext<LoginVideoView>) {}

    func makeUIView(context _: Context) -> UIView {
        PlayerUIView(frame: .zero)
    }
}

private class PlayerUIView: UIView {
    private let playerLayer = AVPlayerLayer()
    private var didPlayToEndCancellable: AnyCancellable?
    private var willEnterForegroundCancellable: AnyCancellable?

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override init(frame: CGRect) {
        super.init(frame: frame)

        // Load the resource
        let fileUrl = Bundle.main.url(forResource: "9x16_pillow", withExtension: "mp4")!

        // Setup the player
        let player = AVPlayer(playerItem: AVPlayerItem(url: fileUrl))

        playerLayer.player = player
        playerLayer.videoGravity = .resizeAspectFill
        layer.addSublayer(playerLayer)

        // Setup looping
        player.actionAtItemEnd = .none

        // The category must be set before playback starts or the implicit activation
        // ducks other apps' audio; only setActive is slow enough to need its own thread.
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: .mixWithOthers)

        Task.detached(priority: .userInitiated) {
            try? AVAudioSession.sharedInstance().setActive(true)
        }

        // Start the movie
        player.playImmediately(atRate: 1)

        didPlayToEndCancellable = NotificationCenter.default
            .publisher(for: .AVPlayerItemDidPlayToEndTime, object: player.currentItem)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.playerItemDidReachEnd() }

        willEnterForegroundCancellable = NotificationCenter.default
            .publisher(for: UIApplication.willEnterForegroundNotification)
            .sink { [weak self] _ in self?.didEnterForeground() }
    }

    func didEnterForeground() {
        playerLayer.player?.play()
    }

    func playerItemDidReachEnd() {
        if let view = snapshotView(afterScreenUpdates: false) {
            addSubview(view)
            view.snp.makeConstraints { make in
                make.edges.equalToSuperview()
            }
            UIView.animate(withDuration: 0.1, delay: 0.1) {
                view.alpha = 0
            } completion: { _ in
                view.removeFromSuperview()
            }

            playerLayer.player?.seek(to: .zero)
            playerLayer.player?.play()
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        playerLayer.frame = bounds
    }
}
