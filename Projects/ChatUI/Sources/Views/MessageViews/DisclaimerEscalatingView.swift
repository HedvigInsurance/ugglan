import ChatCore
import SwiftUI
import hCore
import hCoreUI

struct DisclaimerEscalatingView: View {
    let disclaimer: MessageDisclaimer

    var body: some View {
        VStack(spacing: .padding4) {
            if let title = disclaimer.title {
                HStack(spacing: .padding12) {
                    line
                    hText(title, style: .label)
                        .foregroundColor(hTextColor.Opaque.primary)
                        .multilineTextAlignment(.center)
                        .layoutPriority(1)
                    line
                }
            }
            if let description = disclaimer.description {
                hText(description, style: .label)
                    .foregroundColor(hTextColor.Opaque.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private var line: some View {
        Rectangle()
            .fill(hBorderColor.secondary)
            .frame(height: 1)
            .accessibilityHidden(true)
    }
}
