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
    // Looping stops when the looper is released.
    private let looper: AVPlayerLooper
    private var willEnterForegroundCancellable: AnyCancellable?

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override init(frame: CGRect) {
        let fileUrl = Bundle.main.url(forResource: "9x16_pillow", withExtension: "mp4")!
        let player = AVQueuePlayer()
        looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: fileUrl))
        super.init(frame: frame)

        playerLayer.player = player
        playerLayer.videoGravity = .resizeAspectFill
        layer.addSublayer(playerLayer)

        // The category must be set before playback starts or the implicit activation
        // ducks other apps' audio; only setActive is slow enough to need its own thread.
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: .mixWithOthers)

        Task.detached(priority: .userInitiated) {
            try? AVAudioSession.sharedInstance().setActive(true)
        }

        player.play()

        willEnterForegroundCancellable = NotificationCenter.default
            .publisher(for: UIApplication.willEnterForegroundNotification)
            .sink { [weak self] _ in self?.resumePlayback() }
    }

    private func resumePlayback() {
        playerLayer.player?.play()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        playerLayer.frame = bounds
    }
}
