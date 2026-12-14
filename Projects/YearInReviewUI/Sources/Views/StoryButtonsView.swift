import SwiftUI
import YearInReviewCore
import hCoreUI

/// The current story's action button, if it has one
struct StoryButtonsView: View {
    let vm: YearInReviewScreenViewModel

    var body: some View {
        if let action = vm.currentStory.action {
            StoryActionButton(vm: vm, action: action)
        }
    }
}

private struct StoryActionButton: View {
    @State private var isLoading = false
    let vm: YearInReviewScreenViewModel
    let action: StoryAction

    var body: some View {
        hButton(.large, .primaryAlt, content: .init(title: action.title)) {
            isLoading = true
            await vm.open(action)
            isLoading = false
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: CGRect.self) { proxy in
            proxy.frame(in: .global)
        } action: { frame in
            vm.actionButtonFrame = frame
        }
        .hButtonIsLoading(isLoading)
        .disabled(isLoading)
    }
}
