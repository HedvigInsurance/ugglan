import AppStateContainer
import Foundation
import HomeCore
import SwiftUI
import hCore
import hCoreUI

struct ImportantMessageView: View {
    let importantMessage: ImportantMessage
    @AppObservedObject var store: HomeStore
    @State var showSafariView = false
    @State var urlLink: URL?
    var body: some View {
        if importantMessage.message != "" {
            if let linkInfo = importantMessage.linkInfo {
                InfoCard(text: importantMessage.message, type: importantMessage.severity.notificationType)
                    .buttons(
                        [
                            .init(
                                buttonTitle: L10n.ImportantMessage.hide,
                                buttonAction: {
                                    store.hideImportantMessage(id: importantMessage.id)
                                }
                            ),
                            .init(
                                buttonTitle: linkInfo.text,
                                buttonAction: {
                                    urlLink = linkInfo.link
                                    showSafariView = true
                                }
                            ),
                        ]
                    )
                    .sheet(isPresented: $showSafariView) {
                        SafariView(url: $urlLink)
                    }
            } else {
                InfoCard(text: importantMessage.message, type: importantMessage.severity.notificationType)
                    .buttons(
                        [
                            .init(
                                buttonTitle: L10n.ImportantMessage.hide,
                                buttonAction: {
                                    store.hideImportantMessage(id: importantMessage.id)
                                }
                            )
                        ]
                    )
            }
        }
    }
}

extension ImportantMessageSeverity {
    fileprivate var notificationType: NotificationType {
        switch self {
        case .info: .info
        case .warning: .attention
        case .error: .error
        }
    }
}
