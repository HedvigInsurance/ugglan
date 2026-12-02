import Combine
import Observation
import UIKit

/// Manages scroll behavior and positioning for the claim chat interface
@MainActor
@Observable
final class ClaimChatScrollCoordinator {
    // MARK: - Constants
    /// Threshold ratio (0.6 = 60%) above which the input is merged with content instead of being fixed at bottom
    private let inputHeightThreshold: CGFloat = 0.6
    /// Top padding applied to content to provide spacing above the first message
    let topPadding: CGFloat = 32

    // MARK: - Published State
    var isInputScrolledOffScreen = false
    var shouldMergeInputWithContent = false
    /// While a new step is presented, its docked input is laid out (and measured) but kept hidden, without the
    /// scroll down arrow, until the chat has scrolled to make room for it. Cleared as soon as the member scrolls.
    var isInputRevealPending = false {
        didSet { checkForScrollOffset() }
    }

    // MARK: - Properties
    @ObservationIgnored var scrollViewHeight: CGFloat = 0
    @ObservationIgnored var scrollViewBottomInset: CGFloat = 0
    @ObservationIgnored weak var scrollView: UIScrollView? {
        didSet {
            scrollCancellable = scrollView?.publisher(for: \.contentOffset)
                .throttle(for: .milliseconds(200), scheduler: DispatchQueue.main, latest: true)
                .removeDuplicates()
                .sink(receiveValue: { [weak self] _ in
                    if self?.scrollView?.viewController?.presentedViewController == nil,
                        self?.isScrolledByMember == true
                    {
                        UIApplication.dismissKeyboard()
                    }
                    if self?.isScrolledByMember == true {
                        self?.isInputRevealPending = false
                    }
                    self?.checkForScrollOffset()
                })
        }
    }

    private var isScrolledByMember: Bool {
        guard let scrollView else { return false }
        return scrollView.isTracking || scrollView.isDragging || scrollView.isDecelerating
    }

    @ObservationIgnored private var scrollCancellable: AnyCancellable?

    // MARK: - Dependencies
    @ObservationIgnored private var totalStepsHeight: (() -> CGFloat)?
    @ObservationIgnored private var currentStepInputHeight: (() -> CGFloat)?

    func configure(
        totalStepsHeight: @escaping () -> CGFloat,
        currentStepInputHeight: @escaping () -> CGFloat
    ) {
        self.totalStepsHeight = totalStepsHeight
        self.currentStepInputHeight = currentStepInputHeight
    }

    /// Scrolls to the bottom of the scroll view
    func scrollToBottom() {
        guard let scrollView else { return }
        let bottomOffset = CGPoint(
            x: 0,
            y: scrollView.contentSize.height - scrollView.bounds.size.height + scrollView.contentInset.bottom + 40
        )
        scrollView.setContentOffset(bottomOffset, animated: true)
        checkForScrollOffset()
    }

    /// Checks if the current step input should be hidden based on scroll position
    func checkForScrollOffset() {
        guard let scrollView,
            let getTotalHeight = totalStepsHeight,
            let getInputHeight = currentStepInputHeight
        else { return }

        let inputHeight = getInputHeight()
        let totalHeight = getTotalHeight()

        // If current step bottom input part is huge, merge it with the form
        if inputHeight / scrollView.frame.size.height > inputHeightThreshold {
            shouldMergeInputWithContent = true
            return
        }

        shouldMergeInputWithContent = false

        let isOffScreen = inputHeight > availableInputHeight(in: scrollView, totalHeight: totalHeight)
        isInputScrolledOffScreen = isOffScreen && !isInputRevealPending
    }

    /// Whether the pending input doesn't fit below the steps at the current scroll position
    var isPendingInputCutOff: Bool {
        guard isInputRevealPending, !shouldMergeInputWithContent,
            let scrollView,
            let getTotalHeight = totalStepsHeight,
            let getInputHeight = currentStepInputHeight
        else { return false }
        return getInputHeight() > availableInputHeight(in: scrollView, totalHeight: getTotalHeight())
    }

    /// Space left below the steps for the input at the current scroll position
    /// Available height = visible area + scroll offset - content height - padding
    private func availableInputHeight(in scrollView: UIScrollView, totalHeight: CGFloat) -> CGFloat {
        scrollView.frame.size.height  // Visible scroll view height
            - scrollView.safeAreaInsets.top  // Minus top safe area
            + scrollView.contentOffset.y  // Plus scroll offset
            - totalHeight  // Minus total content height
            + scrollView.adjustedContentInset.top  // Plus content inset
            - topPadding  // Minus top padding
    }
}
