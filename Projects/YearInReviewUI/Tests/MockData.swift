import Foundation
import hCore

@MainActor
struct MockData {
    @discardableResult
    static func createMockURLOpener() -> MockURLOpener {
        let opener = MockURLOpener()
        Dependencies.shared.add(module: Module { () -> URLOpener in opener })
        return opener
    }
}

/// Records opened URLs; with `suspendsOpening` it keeps `open` suspended until `finishOpening()` is called
class MockURLOpener: URLOpener {
    var openedURLs = [URL]()
    var suspendsOpening = false
    private var pendingOpening: CheckedContinuation<Void, Never>?

    func openWithoutMasking(_ url: URL) async -> Bool {
        await open(url)
    }

    func open(_ url: URL) async -> Bool {
        openedURLs.append(url)
        if suspendsOpening {
            await withCheckedContinuation { pendingOpening = $0 }
        }
        return true
    }

    func finishOpening() {
        pendingOpening?.resume()
        pendingOpening = nil
    }
}
