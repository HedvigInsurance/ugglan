import SwiftUI
import hCore
import hCoreUI

/// One bar per story, shown in the navigation bar; the current one fills up as the story plays
struct StoryProgressBar: View {
    let vm: YearInReviewScreenViewModel

    var body: some View {
        HStack(spacing: .padding4) {
            ForEach(vm.stories.indices, id: \.self) { index in
                ProgressView(value: vm.barProgress[index])
                    .progressViewStyle(hProgressViewStyle())
            }
        }
        // VoiceOver can't tap either half of the story, so the bars are one adjustable element that switches story
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.yearInReviewTitle)
        .accessibilityValue(L10n.a11YYearInReviewStoryPosition(vm.currentIndex + 1, vm.stories.count))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment:
                vm.goToAdjacentStory(forward: true)
            case .decrement:
                vm.goToAdjacentStory(forward: false)
            @unknown default:
                break
            }
        }
    }
}
