import SwiftUI
import hCore
import hCoreUI

/// The story's media, title and description, stacked top to bottom. In landscape the media sits on the left,
/// with the title and description next to it
struct StoryContentView: View {
    let vm: StoriesScreenViewModel
    /// The form's visible height, so the portrait layout can keep the title and description on screen
    let formHeight: CGFloat
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    var body: some View {
        Group {
            if verticalSizeClass == .compact {
                HStack(alignment: .top, spacing: .padding16) {
                    StoryMediaView(vm: vm)
                    VStack(alignment: .leading, spacing: .padding8) {
                        texts
                        Spacer()
                        StoryButtonsView(vm: vm)
                            .id(vm.currentIndex)
                    }
                }
            } else {
                StoryPortraitLayout(availableHeight: portraitAvailableHeight, spacing: .padding16) {
                    StoryMediaView(vm: vm)
                        .padding(.horizontal, StoryConstants.portraitHorizontalPadding)
                        .layoutValue(key: StoryMediaRole.self, value: true)
                    texts
                        .withSectionPadding()
                        // The section's own padding is turned off above, so it is only skipped for the media
                        .hWithoutHorizontalPadding(.none)
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    /// What the form leaves for the content once the button attached below is taken
    private var portraitAvailableHeight: CGFloat {
        formHeight - vm.bottomAttachedHeight - StoryConstants.formBottomPadding
    }

    /// Title directly followed by the description, with no spacing between the two
    private var texts: some View {
        VStack(alignment: .leading, spacing: 0) {
            title
            description
        }
    }

    private var title: some View {
        hText(vm.currentStory.title, style: .body1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .opacity(vm.reveal.title ? 1 : 0)
    }

    private var description: some View {
        MarkdownView(
            config: .init(
                text: vm.currentStory.description,
                fontStyle: .body1,
                color: hTextColor.Opaque.secondary,
                linkColor: hTextColor.Opaque.primary,
                linkUnderlineStyle: .single,
                isSelectable: false,
                boldFont: Fonts.fontFor(style: .body1),
                boldColor: hTextColor.Opaque.primary
            ) { url in
                NotificationCenter.default.post(name: .openDeepLink, object: url)
            }
        )
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .opacity(vm.reveal.description ? 1 : 0)
    }
}
