import SwiftUI
import YearInReviewCore
import hCoreUI

/// Plays the stories it is given. `YearInReviewStore` fetches them, and the screen is only presented when there
/// is at least one, so it never loads or shows an empty state itself
public struct YearInReviewScreen: View {
    @State private var vm: YearInReviewScreenViewModel
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityVoiceOverEnabled) private var isVoiceOverEnabled
    @Environment(\.accessibilitySwitchControlEnabled) private var isSwitchControlEnabled

    public init(stories: [Story]) {
        self._vm = State(wrappedValue: YearInReviewScreenViewModel(stories: stories))
    }

    public var body: some View {
        GeometryReader { proxy in
            hForm {
                hSection {
                    // Keyed by index, so each story starts with fresh views. Video stories all show the view model's
                    // one player. Hidden only while a first video story's size and first frame load
                    StoryContentView(vm: vm, story: vm.currentStory)
                        .id(vm.currentIndex)
                        .opacity(vm.isShowingContent ? 1 : 0)
                        .accessibilityHidden(!vm.isShowingContent)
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
        .trackVisibility(as: YearInReviewScreen.self)
        .onAppear { vm.startPlaying() }
        .onDisappear { vm.stopPlaying() }
        .onChange(of: isVoiceOverEnabled || isSwitchControlEnabled, initial: true) { _, isAssistiveTechOn in
            vm.advancesAutomatically = !isAssistiveTechOn
        }
    }

    /// Only when the current story has an action
    private var actionButton: AnyView? {
        guard vm.currentStory.action != nil, vm.isShowingContent else { return nil }
        return AnyView(
            hSection {
                StoryButtonsView(vm: vm)
                    .id(vm.currentIndex)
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

#Preview {
    YearInReviewScreen(stories: YearInReviewClientDemo.stories)
        .embededInNavigation(tracking: "")
}
