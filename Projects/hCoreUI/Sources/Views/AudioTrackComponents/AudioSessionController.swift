import AVFAudio
import Foundation

/// `AVAudioSession` (de)activation is blocking and must not run on the main thread.
/// All calls go through one serial queue so activate/deactivate are applied in the order they were issued.
public enum AudioSessionController {
    private static let queue = DispatchQueue(label: "com.hedvig.audioSession", qos: .userInitiated)

    public static func activate(
        category: AVAudioSession.Category,
        options: AVAudioSession.CategoryOptions,
    ) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            queue.async {
                do {
                    let session = AVAudioSession.sharedInstance()
                    try session.setCategory(category, mode: .default, options: options)
                    try session.setActive(true)
                    continuation.resume()
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    /// `prepareToRecord()` and `record()` implicitly (re)activate the audio session, so they run on the queue too.
    public static func startRecorder(at filePath: URL) async throws -> AVAudioRecorder {
        let box = try await withCheckedThrowingContinuation {
            (continuation: CheckedContinuation<UncheckedBox<AVAudioRecorder>, Error>) in
            queue.async {
                do {
                    // Ensure directory exists
                    let directory = filePath.deletingLastPathComponent()
                    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

                    // Remove existing file
                    if FileManager.default.fileExists(atPath: filePath.path) {
                        try FileManager.default.removeItem(at: filePath)
                    }

                    let settings: [String: Any] = [
                        AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
                        AVSampleRateKey: 44100,
                        AVNumberOfChannelsKey: 1,
                        AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue,
                    ]

                    let recorder = try AVAudioRecorder(url: filePath, settings: settings)
                    recorder.isMeteringEnabled = true
                    recorder.prepareToRecord()
                    recorder.record()
                    continuation.resume(returning: UncheckedBox(value: recorder))
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
        return box.value
    }

    /// `play()` implicitly (re)activates the audio session, so it runs on the queue.
    /// `pause()`/`stop()` go through the queue too so they can't overtake a pending `play()`.
    public static func play(_ player: AVAudioPlayer) async {
        let box = UncheckedBox(value: player)
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            queue.async {
                box.value.play()
                continuation.resume()
            }
        }
    }

    /// `prepareToPlay()` acquires the audio hardware, which implicitly activates the audio session.
    public static func prepare(_ player: AVAudioPlayer) {
        let box = UncheckedBox(value: player)
        queue.async { box.value.prepareToPlay() }
    }

    public static func pause(_ player: AVAudioPlayer) {
        let box = UncheckedBox(value: player)
        queue.async { box.value.pause() }
    }

    public static func stop(_ player: AVAudioPlayer) {
        let box = UncheckedBox(value: player)
        queue.async { box.value.stop() }
    }

    /// Hands audio objects between the main actor and the serial audio-session queue; they are only ever touched
    /// from one of them at a time.
    private struct UncheckedBox<Value>: @unchecked Sendable {
        let value: Value
    }

    public static func deactivate() {
        queue.async {
            do {
                try AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            } catch {
                print("Failed to deactivate audio session: \(error)")
            }
        }
    }
}
