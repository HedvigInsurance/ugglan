import SwiftUI
import UIKit
import hCoreUI

/// Chat message list backed by a `UICollectionView`. Rows are stacked upward from a fixed point, so prepending
/// older messages doesn't move the visible ones (a SwiftUI `ScrollView` can't do that during a drag on iOS 17).
struct ChatMessagesView<Row: View, TypingIndicator: View>: UIViewRepresentable {
    /// Oldest first.
    let messageIds: [String]
    let showsTypingIndicator: Bool
    /// Changing this scrolls to the newest message.
    let scrollToBottomTrigger: String?
    /// Navigation bar and input bar heights; the list scrolls under them.
    let obscuredInsets: EdgeInsets
    /// Called when scrolling to within a screen of the oldest loaded message.
    let onApproachingTop: () -> Void
    @ViewBuilder let row: (String) -> Row
    @ViewBuilder let typingIndicator: () -> TypingIndicator

    func makeCoordinator() -> ChatMessagesCoordinator {
        ChatMessagesCoordinator()
    }

    func makeUIView(context: Context) -> ChatMessagesCollectionView {
        let collectionView = ChatMessagesCollectionView()
        context.coordinator.setUp(collectionView)
        return collectionView
    }

    func updateUIView(_ collectionView: ChatMessagesCollectionView, context: Context) {
        let coordinator = context.coordinator
        coordinator.onApproachingTop = onApproachingTop
        coordinator.makeRow = { id in AnyView(row(id)) }
        coordinator.makeTypingIndicator = { AnyView(typingIndicator()) }
        var items = messageIds
        if showsTypingIndicator {
            items.append(ChatMessagesCoordinator.typingIndicatorId)
        }
        let insets = UIEdgeInsets(top: obscuredInsets.top, left: 0, bottom: obscuredInsets.bottom, right: 0)
        if collectionView.obscuredInsets != insets {
            // Animated even when SwiftUI's change isn't (e.g. the input growing), so the rows move smoothly. Not while
            // dragging, where the list follows the finger.
            if !context.transaction.disablesAnimations, collectionView.window != nil, !collectionView.isDragging {
                let changes = {
                    collectionView.obscuredInsets = insets
                    collectionView.layoutIfNeeded()
                }
                if context.transaction.animation == nil, UIView.inheritedAnimationDuration > 0 {
                    // The keyboard: SwiftUI lays out for it inside UIKit's keyboard animation block, with no SwiftUI
                    // animation. Applied in that block, the rows move on the keyboard's own curve; a separate
                    // animation here would make them trail behind it.
                    changes()
                } else if #available(iOS 18.0, *) {
                    // The bars' own animation, so the rows move together with them.
                    UIView.animate(context.transaction.animation ?? .smooth, changes: changes)
                } else {
                    UIView.animate(
                        withDuration: 0.35,
                        delay: 0,
                        options: [.beginFromCurrentState, .allowUserInteraction],
                        animations: changes
                    )
                }
            } else {
                collectionView.obscuredInsets = insets
            }
        }
        coordinator.update(items: items)
        if scrollToBottomTrigger != coordinator.lastScrollToBottomTrigger {
            coordinator.lastScrollToBottomTrigger = scrollToBottomTrigger
            if scrollToBottomTrigger != nil {
                collectionView.scrollToBottom(animated: true)
            }
        }
    }
}

@MainActor
final class ChatMessagesCoordinator: NSObject, UICollectionViewDelegate {
    static let typingIndicatorId = "ChatMessagesView.typingIndicator"

    var onApproachingTop: () -> Void = { /* replaced by ChatMessagesView */  }
    var makeRow: (String) -> AnyView = { _ in AnyView(EmptyView()) }
    var makeTypingIndicator: () -> AnyView = { AnyView(EmptyView()) }
    var lastScrollToBottomTrigger: String?

    private weak var collectionView: ChatMessagesCollectionView?
    private var dataSource: UICollectionViewDiffableDataSource<Int, String>?
    private var items: [String] = []
    private var wasApproachingTop = false

    func setUp(_ collectionView: ChatMessagesCollectionView) {
        self.collectionView = collectionView
        collectionView.delegate = self
        collectionView.layout.identifier = { [weak self] index in
            guard let self, self.items.indices.contains(index) else { return "" }
            return self.items[index]
        }
        let registration = UICollectionView.CellRegistration<ChatMessageCell, String> { [weak self] cell, _, id in
            guard let self else { return }
            let isTypingIndicator = id == Self.typingIndicatorId
            cell.contentConfiguration = UIHostingConfiguration {
                // Built in a `body`, so the row re-renders when the observable state it reads changes (e.g. which
                // message shows "Delivered"). Built here, outside any `body`, those reads wouldn't be tracked.
                ChatHostedRow { [weak self] in
                    guard let self else { return AnyView(EmptyView()) }
                    return isTypingIndicator ? self.makeTypingIndicator() : self.makeRow(id)
                }
            }
            .margins(.all, 0)
            .minSize(height: 0)
        }
        dataSource = UICollectionViewDiffableDataSource(collectionView: collectionView) {
            collectionView,
            indexPath,
            id in
            collectionView.dequeueConfiguredReusableCell(using: registration, for: indexPath, item: id)
        }
    }

    /// Inserts and removes rows; content changes update through observation in the hosted views.
    func update(items newItems: [String]) {
        guard newItems != items, let collectionView, let dataSource else { return }
        let oldItems = items
        // A prepend keeps the visible rows in place on its own.
        let isPrepend =
            !oldItems.isEmpty && newItems.count > oldItems.count && Array(newItems.suffix(oldItems.count)) == oldItems
        // Other changes shift the rows above them, so keep the top visible row in place unless at the bottom.
        let anchor = isPrepend || collectionView.isAtBottom ? nil : collectionView.topVisibleRow()

        items = newItems
        var snapshot = NSDiffableDataSourceSnapshot<Int, String>()
        snapshot.appendSections([0])
        snapshot.appendItems(newItems)
        dataSource.apply(snapshot, animatingDifferences: false)

        if oldItems.isEmpty {
            collectionView.scrollToBottomOnNextLayout()
            collectionView.animateFirstRowsIn()
        } else if let anchor {
            collectionView.layoutIfNeeded()
            collectionView.restore(anchor)
        }
        // A short page may leave the top still near; re-check. Only when rows were added, so a failed fetch can't loop.
        if newItems.count > oldItems.count {
            wasApproachingTop = false
            DispatchQueue.main.async { [weak self] in
                self?.checkApproachingTop()
            }
        }
    }

    func scrollViewDidScroll(_: UIScrollView) {
        checkApproachingTop()
    }

    /// Fires once on crossing into the top screen of content.
    private func checkApproachingTop() {
        guard let collectionView, !items.isEmpty, !collectionView.pendingScrollToBottom else { return }
        let isApproachingTop = collectionView.distanceFromTop < collectionView.bounds.height
        if isApproachingTop && !wasApproachingTop {
            onApproachingTop()
        }
        wasApproachingTop = isApproachingTop
    }
}

/// Calls `content` from its `body`, so SwiftUI tracks the observable properties it reads.
private struct ChatHostedRow: View {
    let content: () -> AnyView

    var body: some View {
        content()
    }
}

final class ChatMessageCell: UICollectionViewCell {
    override func preferredLayoutAttributesFitting(
        _ layoutAttributes: UICollectionViewLayoutAttributes
    ) -> UICollectionViewLayoutAttributes {
        guard let attributes = layoutAttributes.copy() as? UICollectionViewLayoutAttributes else {
            return layoutAttributes
        }
        let size = contentView.systemLayoutSizeFitting(
            CGSize(width: layoutAttributes.size.width, height: UIView.layoutFittingCompressedSize.height),
            withHorizontalFittingPriority: .required,
            verticalFittingPriority: .fittingSizeLevel
        )
        attributes.size.height = ceil(size.height)
        return attributes
    }
}

/// Limits scrolling to the rows and stays at the bottom when the visible height changes (keyboard, banners).
final class ChatMessagesCollectionView: UICollectionView {
    let layout: ChatMessagesLayout
    /// Set until the first rows have been scrolled to; the offset before that is meaningless.
    private(set) var pendingScrollToBottom = false
    private var lastVisibleHeight: CGFloat = 0
    private var lastBottomInset: CGFloat = 0
    /// SwiftUI's bars, which UIKit's safe area doesn't include.
    var obscuredInsets: UIEdgeInsets = .zero {
        didSet {
            verticalScrollIndicatorInsets = obscuredInsets
            setNeedsLayout()
        }
    }
    private(set) var isAtBottom = true

    init() {
        layout = ChatMessagesLayout()
        super.init(frame: .zero, collectionViewLayout: layout)
        backgroundColor = .clear
        contentInsetAdjustmentBehavior = .automatic
        automaticallyAdjustsScrollIndicatorInsets = false
        selfSizingInvalidation = .enabledIncludingConstraints
        alwaysBounceVertical = true
        keyboardDismissMode = .interactive
        if #available(iOS 26.0, *) {
            // `.automatic` resolves to `.hard` here, which draws a gray dividing line along the top of the bottom bar.
            bottomEdgeEffect.style = .soft
            topEdgeEffect.style = .soft
        }
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private var maxOffset: CGFloat {
        layout.bottomY + ChatMessagesLayout.verticalPadding + obscuredInsets.bottom - bounds.height
    }

    private var minOffset: CGFloat {
        // Content shorter than the screen sits at the bottom.
        min(layout.topY - ChatMessagesLayout.verticalPadding - obscuredInsets.top, maxOffset)
    }

    var distanceFromTop: CGFloat {
        contentOffset.y - minOffset
    }

    override var contentOffset: CGPoint {
        didSet {
            isAtBottom = contentOffset.y >= maxOffset - 1
        }
    }

    func scrollToBottom(animated: Bool) {
        layoutIfNeeded()
        setContentOffset(CGPoint(x: 0, y: maxOffset), animated: animated)
    }

    /// The first messages usually arrive while the screen is still being presented (they're fetched on appear), often
    /// before the list is even in a window, where an animation would play unseen. So the list stays hidden until it's
    /// in a window and any present or push has finished, then fades in and moves up into place.
    func animateFirstRowsIn() {
        alpha = 0
        isWaitingToAnimateIn = true
        animateInWhenVisible()
    }

    private var isWaitingToAnimateIn = false

    override func didMoveToWindow() {
        super.didMoveToWindow()
        animateInWhenVisible()
    }

    private func animateInWhenVisible() {
        guard isWaitingToAnimateIn, window != nil else { return }
        isWaitingToAnimateIn = false
        // On the next turn, so a present or push that is adding this view has started and reports its coordinator.
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if let transition = owningViewController?.transitionCoordinator,
                transition.animate(alongsideTransition: nil, completion: { [weak self] _ in self?.animateIn() })
            {
                return
            }
            animateIn()
        }
    }

    /// Core Animation on the layer, so SwiftUI laying out the view (its frame) can't interfere.
    private func animateIn() {
        layoutIfNeeded()
        alpha = 1
        let opacity = CABasicAnimation(keyPath: "opacity")
        opacity.fromValue = 0
        opacity.toValue = 1
        opacity.duration = 0.35
        opacity.timingFunction = CAMediaTimingFunction(name: .easeOut)
        layer.add(opacity, forKey: "animateIn.opacity")
    }

    /// The view controller showing the list, whose `transitionCoordinator` reports a running present or push.
    private var owningViewController: UIViewController? {
        var responder: UIResponder? = next
        while let current = responder {
            if let viewController = current as? UIViewController {
                return viewController
            }
            responder = current.next
        }
        return nil
    }

    func scrollToBottomOnNextLayout() {
        pendingScrollToBottom = true
        setNeedsLayout()
    }

    func topVisibleRow() -> (indexPath: IndexPath, offsetFromTop: CGFloat)? {
        let visibleTop = contentOffset.y + obscuredInsets.top
        let topmost =
            indexPathsForVisibleItems
            .compactMap { indexPath in layout.layoutAttributesForItem(at: indexPath).map { (indexPath, $0.frame) } }
            .filter { $0.1.maxY > visibleTop }
            .min { $0.1.minY < $1.1.minY }
        return topmost.map { ($0.0, $0.1.minY - contentOffset.y) }
    }

    func restore(_ anchor: (indexPath: IndexPath, offsetFromTop: CGFloat)) {
        guard let frame = layout.layoutAttributesForItem(at: anchor.indexPath)?.frame else { return }
        contentOffset.y = frame.minY - anchor.offsetFromTop
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        updateScrollRange()
        let visibleHeight = bounds.height - obscuredInsets.top - obscuredInsets.bottom
        let visibleHeightChanged = visibleHeight != lastVisibleHeight
        lastVisibleHeight = visibleHeight
        let bottomInsetDelta = obscuredInsets.bottom - lastBottomInset
        lastBottomInset = obscuredInsets.bottom
        if pendingScrollToBottom, bounds.height > 0 {
            pendingScrollToBottom = false
            contentOffset.y = maxOffset
        } else if visibleHeightChanged, isAtBottom {
            contentOffset.y = maxOffset
        } else if bottomInsetDelta != 0, bounds.height > 0, !isDragging {
            // The bottom bar changed size (keyboard, input, banners): move the rows by the same amount, so the ones
            // above the bar stay there instead of being covered or left behind.
            contentOffset.y = min(max(contentOffset.y + bottomInsetDelta, minOffset), maxOffset)
        }
    }

    /// Negative insets clamp the huge content area to the rows.
    private func updateScrollRange() {
        // UIKit adds the safe area on top of `contentInset` (`contentInsetAdjustmentBehavior`), but `minOffset` and
        // `maxOffset` already account for it through `obscuredInsets`, so take it back out.
        let automaticTop = adjustedContentInset.top - contentInset.top
        let automaticBottom = adjustedContentInset.bottom - contentInset.bottom
        let inset = UIEdgeInsets(
            top: -minOffset - automaticTop,
            left: 0,
            bottom: maxOffset - contentSize.height + bounds.height - automaticBottom,
            right: 0
        )
        if contentInset != inset {
            contentInset = inset
        }
    }
}

/// Stacks rows upward from a fixed `bottomY`, so inserting or resizing a row only moves the rows above it.
final class ChatMessagesLayout: UICollectionViewLayout {
    static let contentHeight: CGFloat = 10_000_000
    static let verticalPadding: CGFloat = .padding16
    private static let horizontalPadding: CGFloat = .padding16
    private static let spacing: CGFloat = .padding16
    private static let estimatedHeight: CGFloat = 80

    let bottomY: CGFloat = contentHeight - 1_000
    private(set) var topY: CGFloat = contentHeight - 1_000
    /// Heights are keyed by id so they survive inserts.
    var identifier: (Int) -> String = { _ in "" }

    private var heights: [String: CGFloat] = [:]
    private var frames: [CGRect] = []

    override var collectionViewContentSize: CGSize {
        CGSize(width: collectionView?.bounds.width ?? 0, height: Self.contentHeight)
    }

    override func prepare() {
        super.prepare()
        guard let collectionView else { return }
        let count = collectionView.numberOfSections > 0 ? collectionView.numberOfItems(inSection: 0) : 0
        let width = max(collectionView.bounds.width - 2 * Self.horizontalPadding, 0)
        var frames = [CGRect](repeating: .zero, count: count)
        var maxY = bottomY
        for index in stride(from: count - 1, through: 0, by: -1) {
            let height = heights[identifier(index)] ?? Self.estimatedHeight
            frames[index] = CGRect(x: Self.horizontalPadding, y: maxY - height, width: width, height: height)
            maxY -= height + Self.spacing
        }
        self.frames = frames
        topY = frames.first?.minY ?? bottomY
        // Heights of rows that are gone (a sent message gets a new id once the server confirms it).
        if heights.count > count {
            let ids = Set((0..<count).map(identifier))
            heights = heights.filter { ids.contains($0.key) }
        }
    }

    override func layoutAttributesForElements(in rect: CGRect) -> [UICollectionViewLayoutAttributes]? {
        frames.indices.compactMap { index in
            frames[index].intersects(rect) ? layoutAttributesForItem(at: IndexPath(item: index, section: 0)) : nil
        }
    }

    override func layoutAttributesForItem(at indexPath: IndexPath) -> UICollectionViewLayoutAttributes? {
        guard frames.indices.contains(indexPath.item) else { return nil }
        let attributes = UICollectionViewLayoutAttributes(forCellWith: indexPath)
        attributes.frame = frames[indexPath.item]
        return attributes
    }

    override func shouldInvalidateLayout(forBoundsChange newBounds: CGRect) -> Bool {
        newBounds.width != collectionView?.bounds.width
    }

    override func shouldInvalidateLayout(
        forPreferredLayoutAttributes preferredAttributes: UICollectionViewLayoutAttributes,
        withOriginalAttributes originalAttributes: UICollectionViewLayoutAttributes
    ) -> Bool {
        abs(preferredAttributes.size.height - originalAttributes.size.height) > 0.5
    }

    override func invalidationContext(
        forPreferredLayoutAttributes preferredAttributes: UICollectionViewLayoutAttributes,
        withOriginalAttributes originalAttributes: UICollectionViewLayoutAttributes
    ) -> UICollectionViewLayoutInvalidationContext {
        heights[identifier(preferredAttributes.indexPath.item)] = preferredAttributes.size.height
        let context = super
            .invalidationContext(
                forPreferredLayoutAttributes: preferredAttributes,
                withOriginalAttributes: originalAttributes
            )
        // A resized row moves every row above it. When the row starts below the top of the visible area (e.g. one
        // scrolling in at the bottom, or whose image just loaded), move the content with them so the visible rows
        // stay put. At the bottom, keep the newest row pinned instead.
        if let collectionView = collectionView as? ChatMessagesCollectionView, !collectionView.isAtBottom {
            let visibleTop = collectionView.contentOffset.y + collectionView.obscuredInsets.top
            if originalAttributes.frame.minY >= visibleTop {
                let delta = preferredAttributes.size.height - originalAttributes.size.height
                context.contentOffsetAdjustment = CGPoint(x: 0, y: -delta)
            }
        }
        return context
    }

    // No insert animation; the first rows animate in with the whole list (`animateFirstRowsIn`).
    override func initialLayoutAttributesForAppearingItem(
        at itemIndexPath: IndexPath
    ) -> UICollectionViewLayoutAttributes? {
        layoutAttributesForItem(at: itemIndexPath)
    }
}
