import ChatCore
import Foundation
import SwiftUI
import hCoreUI

@MainActor
extension Message {
    @hColorBuilder
    func bgColor(conversationStatus: ConversationStatus) -> some hColor {
        if case .deepLink(_) = type {
            hBackgroundColor.clear
        } else {
            switch sender {
            case .hedvig:
                hSurfaceColor.Opaque.primary
            case .automation:
                hBackgroundColor.clear
            case .member:
                if conversationStatus == .open {
                    hColorScheme(light: hBlueColor.blue100, dark: hBlueColor.blue900)
                } else {
                    hFillColor.Opaque.disabled
                }
            }
        }
    }

    @hColorBuilder
    var textColor: some hColor {
        switch sender {
        case .hedvig, .automation:
            hTextColor.Opaque.primary
        case .member:
            hColorScheme(light: hTextColor.Opaque.primary, dark: hBlueColor.blue200)
        }
    }

    var horizontalPadding: CGFloat {
        // Automated messages have no bubble, so their text lines up with the label below it.
        if sender == .automation { return 0 }
        switch type {
        case .text:
            return .padding16
        default:
            return 0
        }
    }

    var verticalPadding: CGFloat {
        if sender == .automation { return 0 }
        switch type {
        case .text:
            return .padding8
        default:
            return 0
        }
    }

    var clippingShapeRadius: CGFloat {
        if sender == .automation { return 0 }
        switch type {
        case .text, .otherLink, .file, .crossSell, .unknown:
            return .cornerRadiusXXL
        default:
            return 0
        }
    }
}

struct MessageViewBackground: ViewModifier {
    let message: Message
    let conversationStatus: ConversationStatus

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, message.horizontalPadding)
            .padding(.vertical, message.verticalPadding)
            .background(message.bgColor(conversationStatus: conversationStatus))
            .foregroundColor(message.textColor)
            .clipShape(RoundedRectangle(cornerRadius: message.clippingShapeRadius))
    }
}
