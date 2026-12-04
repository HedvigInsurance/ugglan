import SwiftUI

struct StoryMediaRole: LayoutValueKey {
    static let defaultValue = false
}

struct StoryPortraitLayout: Layout {
    let availableHeight: CGFloat
    let spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions().width
        let sizes = sizes(fitting: width, subviews: subviews)
        let height = sizes.reduce(0) { $0 + $1.height } + totalSpacing(for: subviews)
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal _: ProposedViewSize, subviews: Subviews, cache _: inout ()) {
        var y = bounds.minY
        for (subview, size) in zip(subviews, sizes(fitting: bounds.width, subviews: subviews)) {
            if subview[StoryMediaRole.self] {
                subview.place(at: CGPoint(x: bounds.midX, y: y), anchor: .top, proposal: ProposedViewSize(size))
            } else {
                subview.place(at: CGPoint(x: bounds.minX, y: y), anchor: .topLeading, proposal: ProposedViewSize(size))
            }
            y += size.height + spacing
        }
    }

    private func sizes(fitting width: CGFloat, subviews: Subviews) -> [CGSize] {
        let textProposal = ProposedViewSize(width: width, height: nil)
        var sizes = subviews.map { $0[StoryMediaRole.self] ? .zero : $0.sizeThatFits(textProposal) }
        let textHeight = sizes.reduce(0) { $0 + $1.height }
        let mediaMaxHeight = max(availableHeight - textHeight - totalSpacing(for: subviews), 0)
        for index in subviews.indices where subviews[index][StoryMediaRole.self] {
            sizes[index] = subviews[index].sizeThatFits(ProposedViewSize(width: width, height: mediaMaxHeight))
        }
        return sizes
    }

    private func totalSpacing(for subviews: Subviews) -> CGFloat {
        spacing * CGFloat(max(subviews.count - 1, 0))
    }
}
