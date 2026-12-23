import SwiftUI
import Testing
import UIKit
import hCoreUI

@testable import ChatUI

/// Drives a real `ChatMessagesCollectionView` through its coordinator. Nothing here touches shared globals, so the
/// suite stays top level.
@MainActor
final class TestChatMessagesView {
    private static let rowHeight: CGFloat = 50
    private static let viewSize = CGSize(width: 320, height: 600)

    private let collectionView = ChatMessagesCollectionView()
    private let coordinator = ChatMessagesCoordinator()
    private var approachingTopCount = 0

    init() {
        collectionView.frame = CGRect(origin: .zero, size: Self.viewSize)
        coordinator.setUp(collectionView)
        coordinator.makeRow = { _ in AnyView(Color.clear.frame(height: Self.rowHeight)) }
        coordinator.onApproachingTop = { [weak self] in
            self?.approachingTopCount += 1
        }
        // As in the app, where the list is laid out empty before the first messages arrive.
        collectionView.layoutIfNeeded()
    }

    private func ids(_ range: ClosedRange<Int>) -> [String] {
        range.map { "message\($0)" }
    }

    private func update(_ items: [String]) {
        coordinator.update(items: items)
        collectionView.layoutIfNeeded()
    }

    private func frame(at index: Int) throws -> CGRect {
        try #require(collectionView.layout.layoutAttributesForItem(at: IndexPath(item: index, section: 0))).frame
    }

    /// Where the row is on screen, which is what must not change when rows are added.
    private func screenY(at index: Int) throws -> CGFloat {
        try frame(at: index).minY - collectionView.contentOffset.y
    }

    /// `update(items:)` re-checks the distance to the top on the next main queue turn.
    private func waitForApproachingTopCheck() async {
        try? await Task.sleep(for: .milliseconds(50))
    }

    @Test
    func rowsStackUpwardFromTheBottom() throws {
        let items = ids(1...5)
        update(items)

        let frames = try items.indices.map { try frame(at: $0) }
        #expect(frames.last?.maxY == collectionView.layout.bottomY)
        for (older, newer) in zip(frames, frames.dropFirst()) {
            #expect(abs(newer.minY - older.maxY - .padding16) < 0.01)
        }
        #expect(collectionView.layout.topY == frames.first?.minY)
    }

    @Test
    func prependingOlderMessagesKeepsTheExistingRowsInPlace() throws {
        let items = ids(11...20)
        update(items)
        let framesBefore = try items.indices.map { try frame(at: $0) }
        let offsetBefore = collectionView.contentOffset

        let older = ids(1...10)
        update(older + items)

        let framesAfter = try items.indices.map { try frame(at: $0 + older.count) }
        #expect(framesAfter == framesBefore)
        #expect(collectionView.contentOffset == offsetBefore)
    }

    @Test
    func theFirstMessagesAreShownFromTheBottom() throws {
        update(ids(1...30))

        #expect(collectionView.isAtBottom)
        // The newest row ends one padding above the bottom edge.
        let newest = try frame(at: 29)
        #expect(abs(newest.maxY - collectionView.contentOffset.y - (Self.viewSize.height - .padding16)) < 0.01)
    }

    @Test
    func aNewMessageWhileScrolledUpKeepsTheVisibleRowsInPlace() throws {
        let items = ids(1...30)
        update(items)
        collectionView.contentOffset.y -= 300
        collectionView.layoutIfNeeded()
        #expect(!collectionView.isAtBottom)
        let anchor = try #require(collectionView.topVisibleRow()).indexPath.item
        let screenYBefore = try screenY(at: anchor)

        update(items + ["new"])

        #expect(try abs(screenY(at: anchor) - screenYBefore) < 0.01)
        #expect(!collectionView.isAtBottom)
    }

    /// Unlike the list in `init`, this one gets its first messages before it was ever laid out.
    @Test
    func aFirstFillBeforeAnyLayoutDoesNotReportApproachingTheTop() async {
        let collectionView = ChatMessagesCollectionView()
        let coordinator = ChatMessagesCoordinator()
        var reportCount = 0
        collectionView.frame = CGRect(origin: .zero, size: Self.viewSize)
        coordinator.setUp(collectionView)
        coordinator.makeRow = { _ in AnyView(Color.clear.frame(height: Self.rowHeight)) }
        coordinator.onApproachingTop = { reportCount += 1 }

        coordinator.update(items: ids(1...60))
        collectionView.layoutIfNeeded()
        await waitForApproachingTopCheck()

        #expect(collectionView.isAtBottom)
        #expect(reportCount == 0)
    }

    @Test
    func approachingTheTopIsReportedOncePerCrossing() async {
        update(ids(1...60))
        await waitForApproachingTopCheck()
        #expect(approachingTopCount == 0, "at the bottom of a long list the top is far away")

        // Into the top screen of content, then further up within it.
        collectionView.contentOffset.y -= collectionView.distanceFromTop - 200
        collectionView.layoutIfNeeded()
        collectionView.contentOffset.y -= 50
        collectionView.layoutIfNeeded()
        #expect(approachingTopCount == 1)

        // A new page re-arms the check: still within a screen of the top, so it reports again.
        update(ids(-1...0) + ids(1...60))
        await waitForApproachingTopCheck()
        #expect(approachingTopCount == 2)
    }
}
