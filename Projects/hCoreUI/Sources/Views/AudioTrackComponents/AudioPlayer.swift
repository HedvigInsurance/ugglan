import AVFoundation
import Combine
import Foundation
import SwiftUI
import hCore

@MainActor
@Observable
public class AudioPlayer {
    public init(url: URL?) {
        self.url = url
        sampleHeights = generateGaussianHeights()
    }

    var audioPlayer: AVPlayer?
    let sampleHeights: [Int]
    private var itemStatusObservation: NSKeyValueObservation?
    private var timeObserverToken: Any?
    private var timeControlStatusObservation: NSKeyValueObservation?
    private var didPlayToEndCancellable: AnyCancellable?
    private var playTask: Task<Void, Never>?

    private static weak var activePlayer: AudioPlayer?

    public enum PlaybackState: Equatable {
        case idle
        case playing(paused: Bool)
        case error
        case loading
        case finished
    }

    public private(set) var playbackState: PlaybackState = .idle
    private(set) var progress: Double = 0
    public var url: URL?

    func togglePlaying() {
        switch playbackState {
        case .idle, .error, .finished: startPlaying()
        case let .playing(paused): if paused { play() } else { pause() }
        case .loading: break
        }
    }

    private func play() {
        if let active = Self.activePlayer, active !== self {
            active.pause()
        }
        Self.activePlayer = self
        playTask?.cancel()
        playTask = Task { [weak self] in
            try? await Task.detached(priority: .userInitiated) {
                let session = AVAudioSession.sharedInstance()
                try session.setCategory(.playback, mode: .default, options: [])
                try session.setActive(true)
            }
            .value
            guard !Task.isCancelled else { return }
            self?.audioPlayer?.play()
        }
    }

    func pause() {
        switch playbackState {
        case .playing, .loading:
            playTask?.cancel()
            audioPlayer?.pause()
            playbackState = .playing(paused: true)
        case .idle, .error, .finished:
            break
        }
    }

    func observePlayer() {
        didPlayToEndCancellable = NotificationCenter.default
            .publisher(for: .AVPlayerItemDidPlayToEndTime, object: audioPlayer?.currentItem)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.playbackState = .finished }

        timeControlStatusObservation = audioPlayer?
            .observe(\.timeControlStatus) { [weak self] _, _ in
                Task { @MainActor [weak self] in
                    guard let self, playbackState != .error else { return }
                    switch audioPlayer?.timeControlStatus {
                    case .playing: playbackState = .playing(paused: false)
                    case .waitingToPlayAtSpecifiedRate: playbackState = .loading
                    default: if playbackState != .finished { playbackState = .playing(paused: true) }
                    }
                }
            }
    }

    func scrub(to progress: Double) {
        if audioPlayer == nil { startPlaying() }
        playTask?.cancel()
        audioPlayer?.pause()
        playbackState = .playing(paused: true)
        self.progress = progress
        // The duration is not a number until the item has loaded; a release before that plays from the start.
        guard let duration = audioPlayer?.currentItem?.duration, duration.isNumeric else { return }
        audioPlayer?.seek(to: CMTimeMakeWithSeconds(duration.seconds * progress, preferredTimescale: 1000))
    }

    private func teardownCurrentPlayer() {
        guard let audioPlayer else { return }
        if let timeObserverToken {
            audioPlayer.removeTimeObserver(timeObserverToken)
            self.timeObserverToken = nil
        }
        timeControlStatusObservation = nil
        didPlayToEndCancellable = nil
        itemStatusObservation = nil
        self.audioPlayer = nil
    }

    private func startPlaying() {
        teardownCurrentPlayer()
        guard let url else { return }
        createPlayer(for: url)
        playbackState = .loading
        play()
    }

    private func createPlayer(for url: URL) {
        let playerItem = AVPlayerItem(url: url)
        audioPlayer = AVPlayer(playerItem: playerItem)
        observePlayer()
        timeObserverToken = audioPlayer?
            .addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 50), queue: .main) { [weak self] time in
                MainActor.assumeIsolated {
                    guard let item = self?.audioPlayer?.currentItem, item.status == .readyToPlay else { return }
                    self?.progress = time.seconds / item.duration.seconds
                }
            }

        itemStatusObservation = playerItem.observe(
            \.status,
            changeHandler: { [weak self] item, _ in
                if item.status == .failed {
                    Task { @MainActor in self?.playbackState = .error }
                }
            }
        )

        audioPlayer?.actionAtItemEnd = .pause
    }
}
