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
                    // Keyed by index, so the shown story keeps its views (and its video playing) while the next
                    // one lays out hidden until its video can be shown. Only the shown story is measured, so the
                    // hidden one doesn't move or resize it
                    ShownStoryLayout(anchor: contentAlignment == .center ? .center : .top) {
                        ForEach(vm.laidOutIndices, id: \.self) { index in
                            let isShown = index == vm.shownIndex
                            StoryContentView(vm: vm, story: vm.stories[index], isShown: isShown) {
                                vm.mediaSized(forStoryAt: index)
                            }
                            .layoutValue(key: IsShownStory.self, value: isShown)
                            .opacity(isShown ? 1 : 0)
                            .allowsHitTesting(isShown)
                            .accessibilityHidden(!isShown)
                        }
                    }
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
            // Pinned below the scroll view, so the button stays at the bottom even when the content scrolls. On
            // the primary background, like the rest of the screen, instead of blurring the story behind it. Set
            // through the environment rather than `hFormAlwaysAttachToBottom`, so a story without an action gets
            // no bar at all (hForm pads and backs any attached view, even an empty one)
            .environment(\.hFormAlwaysVisibleBottomAttachedView, actionButton)
            .environment(\.hFormAlwaysVisibleBottomBackground, .primary)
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
        .onAppear { vm.startPlaying() }
        .onDisappear { vm.stopPlaying() }
    }

    /// Only when the shown story has an action
    private var actionButton: AnyView? {
        guard vm.shownStory.action != nil else { return nil }
        return AnyView(
            hSection {
                StoryButtonsView(vm: vm)
                    .id(vm.shownIndex)
            }
        )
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

private struct IsShownStory: LayoutValueKey {
    static let defaultValue = false
}

/// Stacks the stories laid out on screen like a `ZStack`, but takes only the shown story's size
private struct ShownStoryLayout: Layout {
    /// Where the stories are placed within the layout's bounds
    let anchor: UnitPoint

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        subviews.first { $0[IsShownStory.self] }?.sizeThatFits(proposal) ?? .zero
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) {
        let point = CGPoint(
            x: bounds.minX + bounds.width * anchor.x,
            y: bounds.minY + bounds.height * anchor.y
        )
        for subview in subviews {
            subview.place(at: point, anchor: anchor, proposal: proposal)
        }
    }
}

#Preview {
    StoriesScreen(stories: YearInReviewClientDemo.stories)
        .embededInNavigation(tracking: "")
}
