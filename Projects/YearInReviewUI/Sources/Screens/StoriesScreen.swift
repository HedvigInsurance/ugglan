import SwiftUI
import YearInReviewCore
import hCoreUI

/// Plays the stories it is given. `YearInReviewStore` fetches them, and the screen is only presented when there
/// is at least one, so it never loads or shows an empty state itself
public struct StoriesScreen: View {
    @State private var vm: StoriesScreenViewModel
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    public init(stories: [Story]) {
        self._vm = State(wrappedValue: StoriesScreenViewModel(stories: stories))
    }

    public var body: some View {
        GeometryReader { proxy in
            hForm {
                hSection {
                    StoryContentView(vm: vm)
                        .id(vm.currentIndex)
                        // Fills the form so the whole screen takes touches; centred in landscape and on iPad
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: contentAlignment)
                        .contentShape(Rectangle())
                }
                // When stacked the media only keeps its own smaller padding, so the texts add the section
                // padding back themselves
                .hWithoutHorizontalPadding(
                    StoryContentView.isSideBySide(vertical: verticalSizeClass, horizontal: horizontalSizeClass)
                        ? .none : .section
                )
            }
            .hFormAttachToBottom {
                hSection {
                    StoryButtonsView(vm: vm)
                        .id(vm.currentIndex)
                }
                .padding(.top, .padding16)
            }
            .sectionContainerStyle(.transparent)
            .hFormContentPosition(.center)
            // Simultaneous so the touch is not held back until the hForm scroll view's pan gesture fails,
            // which would only deliver it on finger up and make pausing on hold impossible
            .simultaneousGesture(touchGesture(midX: proxy.frame(in: .global).midX))
            .toolbar {
                ToolbarItem(placement: .principal) {
                    // The bar asks for the whole screen width, and the navigation bar clamps it to the room left
                    // between its items. A fixed width would overflow where that room is smaller than expected, like
                    // on iPhone Duo unfolded where the status bar shares the row with the navigation bar
                    StoryProgressBar(vm: vm)
                        .frame(idealWidth: proxy.size.width, maxWidth: .infinity)
                        .padding(.leading, .padding8)
                }
            }
        }
        // Restarted for every story and cancelled when the screen goes away
        .task(id: vm.currentIndex) {
            await vm.playCurrentStory()
        }
    }

    private var contentAlignment: Alignment {
        StoryContentView.isSideBySide(vertical: verticalSizeClass, horizontal: horizontalSizeClass) ? .center : .top
    }

    /// In the global coordinate space so touches can be compared with the action button's frame
    private func touchGesture(midX: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .onChanged { gesture in
                // The gesture is simultaneous, so a tap on the action button would otherwise also switch story
                guard !vm.isOnActionButton(gesture.startLocation) else { return }
                vm.touchBegan()
            }
            .onEnded { gesture in
                guard !vm.isOnActionButton(gesture.startLocation) else { return }
                vm.touchEnded(isOnLeadingHalf: gesture.location.x < midX)
            }
    }
}

#Preview {
    StoriesScreen(stories: YearInReviewClientDemo.stories)
        .embededInNavigation(tracking: "")
}
