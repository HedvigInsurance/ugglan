import SwiftUI
import hCoreUI

/// One bar per story, shown in the navigation bar; the current one fills up as the story plays
struct StoryProgressBar: View {
    let vm: StoriesScreenViewModel

    var body: some View {
        HStack(spacing: .padding4) {
            ForEach(vm.stories.indices, id: \.self) { index in
                ProgressView(value: vm.barProgress[index])
                    .progressViewStyle(hProgressViewStyle())
            }
        }
    }
}
