import SwiftUI
import hCore

public struct QuoteDisplayItemView: View {
    let displayItem: QuoteDisplayItem
    let verticalPadding: CGFloat

    public init(
        displayItem: QuoteDisplayItem,
        verticalPadding: CGFloat = .padding4
    ) {
        self.displayItem = displayItem
        self.verticalPadding = verticalPadding
    }

    public var body: some View {
        hRow {
            HStack(alignment: .top) {
                displayTitleView
                Spacer()
                displayValueView
            }
        }
        .verticalPadding(verticalPadding)
        .foregroundColor(hTextColor.Opaque.secondary)
        .hWithoutDivider
        .accessibilityElement(children: .combine)
        .accessibilityHidden(displayItem.crossDisplayTitle)
    }

    @ViewBuilder
    private var displayTitleView: some View {
        if displayItem.crossDisplayTitle {
            hText(displayItem.displayTitle, style: .body1)
                .strikethrough()
                .accessibilityHidden(true)
        } else {
            hText(displayItem.displayTitle, style: .body1)
        }
    }

    @ViewBuilder
    private var displayValueView: some View {
        let displayValue = displayItem.displayValue
        if displayItem.crossDisplayTitle {
            hText(displayValue, style: .body1)
                .strikethrough()
                .accessibilityHidden(true)
        } else if let previousDisplayValue = displayItem.previousDisplayValue {
            HStack(spacing: .padding4) {
                hText(previousDisplayValue, style: .body1)
                    .strikethrough()
                    .accessibilityHidden(true)
                hText(displayValue, style: .body1)
                    .foregroundColor(hTextColor.Opaque.primary)
            }
        } else {
            hText(displayValue, style: .body1)
        }
    }
}

struct DocumentRowItemView: View {
    let document: hPDFDocument
    let onTap: (hPDFDocument) -> Void

    var body: some View {
        hRow {
            HStack {
                hAttributedTextView(
                    text: AttributedPDF().attributedPDFString(for: document.displayName),
                    useSecondaryColor: true
                )
                .padding(.horizontal, -6)
                Spacer()
                hCoreUIAssets.arrowNorthEast.view
                    .resizable()
                    .frame(width: 24, height: 24)
            }
            .foregroundColor(hTextColor.Opaque.secondary)
        }
        .onTapGesture {
            onTap(document)
        }
        .accessibilityAddTraits(.isButton)
        .accessibilityAction {
            onTap(document)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}
