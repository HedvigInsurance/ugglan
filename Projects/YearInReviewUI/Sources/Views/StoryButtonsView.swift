import SwiftUI
import YearInReviewCore
import hCoreUI

/// The current story's action button, if it has one
struct StoryButtonsView: View {
    let vm: StoriesScreenViewModel

    var body: some View {
        // Laid out from the start so the content above keeps its size, but neither tappable nor read out until
        // it is revealed
        if let action = vm.currentStory.action {
            StoryActionButton(vm: vm, action: action)
                .opacity(vm.reveal.action ? 1 : 0)
                .allowsHitTesting(vm.reveal.action)
                .accessibilityHidden(!vm.reveal.action)
        }
    }
}

private struct StoryActionButton: View {
    @State private var isLoading = false
    let vm: StoriesScreenViewModel
    let action: StoryAction

    var body: some View {
        hButton(.large, .primary, content: .init(title: action.title)) {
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
