import SwiftUI
import YearInReviewCore
import hCoreUI

/// Plays the stories it is given. `YearInReviewStore` fetches them, and the screen is only presented when there
/// is at least one, so it never loads or shows an empty state itself
public struct StoriesScreen: View {
    @State private var vm: StoriesScreenViewModel
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    public init(stories: [Story]) {
        self._vm = State(wrappedValue: StoriesScreenViewModel(stories: stories))
    }

    public var body: some View {
        GeometryReader { proxy in
            hForm {
                hSection {
                    StoryContentView(vm: vm, formHeight: proxy.size.height)
                        .id(vm.currentIndex)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                        .contentShape(Rectangle())
                }
                // In portrait the media only keeps its own smaller padding, so the texts add the section
                // padding back themselves
                .hWithoutHorizontalPadding(verticalSizeClass == .compact ? .none : .section)
            }
            .hFormAttachToBottom {
                if verticalSizeClass != .compact {
                    hSection {
                        StoryButtonsView(vm: vm)
                            .id(vm.currentIndex)
                    }
                    // Measured together with the button, so the content above leaves room for it too
                    .padding(.top, .padding16)
                    .onGeometryChange(for: CGFloat.self, of: \.size.height) { height in
                        vm.bottomAttachedHeight = height
                    }
                }
            }
            .sectionContainerStyle(.transparent)
            .hFormContentPosition(.top)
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
