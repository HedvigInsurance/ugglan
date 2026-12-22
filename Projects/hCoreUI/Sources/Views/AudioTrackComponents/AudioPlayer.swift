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

    private static weak var activePlayer: AudioPlayer?

    public enum PlaybackState: Equatable {
        case idle
        case playing(paused: Bool)
        case error
        case loading
        case finished
    }

    public internal(set) var playbackState: PlaybackState = .idle {
        didSet {
            if case .playing(paused: true) = playbackState, audioPlayer?.rate != 0 {
                audioPlayer?.pause()
            }
        }
    }

    private(set) var progress: Double = 0
    public var url: URL?

    func togglePlaying() {
        switch playbackState {
        case .idle, .error, .finished:
            startPlaying()
        case let .playing(paused):
            if paused {
                becomeActivePlayer()
                audioPlayer?.play()
            } else {
                audioPlayer?.pause()
            }
        case .loading:
            break
        }
    }

    private func becomeActivePlayer() {
        if let active = Self.activePlayer, active !== self {
            active.pauseForOtherPlayer()
        }
        Self.activePlayer = self
    }

    private func pauseForOtherPlayer() {
        switch playbackState {
        case .playing(paused: false), .loading:
            playbackState = .playing(paused: true)
        case .idle, .error, .finished, .playing(paused: true):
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
                    guard let self else { return }
                    switch audioPlayer?.timeControlStatus {
                    case .playing: playbackState = .playing(paused: false)
                    case .waitingToPlayAtSpecifiedRate: playbackState = .loading
                    default: if playbackState != .finished { playbackState = .playing(paused: true) }
                    }
                }
            }
    }

    func setProgress(to progress: Double) {
        if let duration = audioPlayer?.currentItem?.duration {
            let time = duration.seconds * progress
            audioPlayer?.seek(to: CMTimeMakeWithSeconds(time, preferredTimescale: 1000))
            self.progress = progress
        } else {
            startPlaying()
        }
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
        becomeActivePlayer()
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback)
        try? session.setActive(true)
        if let url {
            createPlayer(for: url)
            audioPlayer?.play()
        }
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
