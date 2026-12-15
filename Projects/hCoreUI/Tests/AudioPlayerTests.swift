import AVFoundation
import Combine
import Foundation
import TestDependencies
import Testing
import os

@testable import hCoreUI

@MainActor
final class AudioPlayerTests {
    private weak var sut: AudioPlayer?

    @Test
    func observePlayerDeliversFinishedOnMainThread() async {
        do {
            let audioPlayer = AudioPlayer(url: nil)
            sut = audioPlayer
            let endOfItemPlayerItem = AVPlayerItem(url: URL(fileURLWithPath: "/dev/null"))
            audioPlayer.audioPlayer = AVPlayer(playerItem: endOfItemPlayerItem)
            audioPlayer.observePlayer()

            let emissionsOnMainThread = OSAllocatedUnfairLock<[Bool]>(initialState: [])
            let emissionsCancellable = audioPlayer.playbackChanges
                .sink { @Sendable _ in
                    emissionsOnMainThread.withLock { $0.append(Thread.isMainThread) }
                }

            await Task.detached {
                NotificationCenter.default.post(name: .AVPlayerItemDidPlayToEndTime, object: endOfItemPlayerItem)
            }
            .value
            await waitUntil(description: "the playback state becomes finished") {
                audioPlayer.playbackState == .finished
            }

            let recordedEmissions = emissionsOnMainThread.withLock { $0 }
            #expect(!recordedEmissions.isEmpty)
            #expect(recordedEmissions.allSatisfy { $0 })
            emissionsCancellable.cancel()
        }

        await expectAudioPlayerReleased()
    }

    private func expectAudioPlayerReleased() async {
        await waitUntil(description: "the audio player is released") { self.sut == nil }
        #expect(sut == nil, "the audio player must not outlive the test that created it")
    }
}
