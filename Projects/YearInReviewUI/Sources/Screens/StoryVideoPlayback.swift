import AVFoundation
import UIKit
import YearInReviewCore

/// What is known about a video before it plays: its size, so the story lays out at its final size, and its first
/// frame, shown until the player has one to draw. Either is nil when it couldn't be read
struct StoryVideoInfo: Sendable {
    var size: CGSize?
    var poster: UIImage?
}

/// The one player every video story plays in. Switching story swaps its item instead of building a new player, and
/// each video's `StoryVideoInfo` is loaded from its asset up front. Videos play from their file in `StoryVideoCache`
/// once it is there.
@MainActor
@Observable
final class StoryVideoPlayback {
    typealias InfoLoader = @Sendable (AVURLAsset) async -> StoryVideoInfo

    /// Muted, so it never plays sound over the member's own audio
    @ObservationIgnored let player = AVQueuePlayer()
    /// Each video's size and first frame, once loaded
    private(set) var infos: [URL: StoryVideoInfo] = [:]
    /// Kept so the item played later reuses what loading the info already fetched
    @ObservationIgnored private var assets: [URL: AVURLAsset] = [:]
    /// Removed once a video's info load ends, whether or not it found anything
    @ObservationIgnored private var infoLoads: [URL: Task<Void, Never>] = [:]
    /// Keeps re-queueing the item so a looping video loops seamlessly; tied to one item, so it is rebuilt per video
    @ObservationIgnored private var looper: AVPlayerLooper?
    @ObservationIgnored private var playingUrl: URL?
    @ObservationIgnored private var isPaused = true
    /// Playback waits for the audio session category, which is set off the main thread
    @ObservationIgnored private var isAudioSessionConfigured = false
    @ObservationIgnored private var audioSessionSetup: Task<Void, Never>?

    init(
        urls: [URL],
        loadInfo: @escaping InfoLoader = StoryVideoPlayback.loadInfo,
        cache: StoryVideoCache? = .shared
    ) {
        player.isMuted = true
        // Stories are short, so start on the first decoded frame instead of waiting until enough is buffered to
        // play through without stalling
        player.automaticallyWaitsToMinimizeStalling = false
        var seen = Set<URL>()
        let uniqueUrls = urls.filter { seen.insert($0).inserted }
        for url in uniqueUrls {
            let asset = AVURLAsset(url: cache?.cachedUrl(for: url) ?? url)
            assets[url] = asset
            infoLoads[url] = Task { [weak self] in
                let info = await loadInfo(asset)
                guard let self else { return }
                infos[url] = info
                infoLoads[url] = nil
            }
        }
        if let cache {
            cacheVideos(uniqueUrls, in: cache)
        }
    }

    isolated deinit {
        infoLoads.values.forEach { $0.cancel() }
        audioSessionSetup?.cancel()
    }

    /// Returns once the video's info has loaded or failed to, or once `timeout` has passed so a slow video can't
    /// hold up the stories. Polls, because awaiting the shared load can't be abandoned when the timeout fires
    func waitUntilLoaded(_ url: URL, timeout: TimeInterval = StoryConstants.videoLoadTimeout) async {
        let deadline = ContinuousClock.now.advanced(by: .seconds(timeout))
        while infoLoads[url] != nil, ContinuousClock.now < deadline, !Task.isCancelled {
            try? await Task.sleep(for: .seconds(StoryConstants.tickInterval))
        }
    }

    /// Plays the video in the shared player, looping it or playing it once and holding its last frame
    func play(_ url: URL, loops: Bool) {
        guard url != playingUrl else { return }
        playingUrl = url
        looper?.disableLooping()
        looper = nil
        player.removeAllItems()
        let item = AVPlayerItem(asset: assets[url] ?? AVURLAsset(url: url))
        // Buffering ahead delays the first frame; a story only needs a little in hand
        item.preferredForwardBufferDuration = StoryConstants.videoForwardBufferDuration
        if loops {
            player.actionAtItemEnd = .advance
            looper = AVPlayerLooper(player: player, templateItem: item)
        } else {
            // A queue player removes a finished item by default, which would leave the layer blank
            player.actionAtItemEnd = .pause
            player.insert(item, after: nil)
        }
        configureAudioSessionIfNeeded()
        updatePlayback()
    }

    /// Empties the player, for a story without a video
    func stop() {
        guard playingUrl != nil else { return }
        playingUrl = nil
        looper?.disableLooping()
        looper = nil
        player.removeAllItems()
    }

    func setPaused(_ isPaused: Bool) {
        self.isPaused = isPaused
        updatePlayback()
    }

    /// Drops expired videos, then downloads the ones that aren't on disk yet, in story order, so each plays from its
    /// file from the next time it is shown. Not tied to this object: a download finishes even if the screen closes,
    /// so the video is cached for the next visit
    private func cacheVideos(_ urls: [URL], in cache: StoryVideoCache) {
        let missing = urls.filter { cache.cachedUrl(for: $0) == nil }
        Task.detached(priority: .utility) { [weak self] in
            cache.removeExpired()
            for url in missing {
                guard let file = await cache.store(url) else { continue }
                await self?.useCachedFile(file, for: url)
            }
        }
    }

    /// A video streaming right now keeps its asset; the file is used the next time the video is shown
    private func useCachedFile(_ file: URL, for url: URL) {
        assets[url] = AVURLAsset(url: file)
    }

    private func updatePlayback() {
        guard isAudioSessionConfigured, playingUrl != nil else { return }
        if isPaused {
            player.pause()
        } else {
            player.play()
        }
    }

    /// Even muted, a playing AVPlayer activates the audio session, which with the default category stops the
    /// member's own music. Set once, before playback starts, so it mixes in instead. Setting it can block while the
    /// session is active, so it is done off the main thread
    private func configureAudioSessionIfNeeded() {
        guard audioSessionSetup == nil else { return }
        audioSessionSetup = Task { [weak self] in
            await Task.detached(priority: .userInitiated) {
                try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: .mixWithOthers)
            }
            .value
            guard let self else { return }
            isAudioSessionConfigured = true
            updatePlayback()
        }
    }

    /// Loads the size and first frame side by side, both from the asset's first video track
    nonisolated static func loadInfo(of asset: AVURLAsset) async -> StoryVideoInfo {
        async let size = loadSize(of: asset)
        async let poster = loadPoster(of: asset)
        return await StoryVideoInfo(size: size, poster: poster)
    }

    /// Reads the first video track's natural size and applies its preferred transform, so a portrait video recorded
    /// sideways reports its upright dimensions
    private nonisolated static func loadSize(of asset: AVURLAsset) async -> CGSize? {
        guard let track = try? await asset.loadTracks(withMediaType: .video).first,
            let (naturalSize, transform) = try? await track.load(.naturalSize, .preferredTransform)
        else { return nil }
        let rect = CGRect(origin: .zero, size: naturalSize).applying(transform)
        let size = CGSize(width: abs(rect.width), height: abs(rect.height))
        return size.width > 0 && size.height > 0 ? size : nil
    }

    /// Decodes the video's first frame, upright, at no more than `StoryConstants.posterMaxDimension` a side
    private nonisolated static func loadPoster(of asset: AVURLAsset) async -> UIImage? {
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(
            width: StoryConstants.posterMaxDimension,
            height: StoryConstants.posterMaxDimension
        )
        guard let (image, _) = try? await generator.image(at: .zero) else { return nil }
        return UIImage(cgImage: image)
    }
}
