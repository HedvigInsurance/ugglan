import SwiftUI
import hCore
import hCoreUI

/// The story's media, title and description, stacked top to bottom. In landscape and on iPad the media sits on the
/// left, with the title and description next to it. The action button is attached to the bottom of the screen
struct StoryContentView: View {
    let vm: StoriesScreenViewModel
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    /// Landscape, or both size classes regular (iPad): the media sits next to the texts instead of above them
    static func isSideBySide(vertical: UserInterfaceSizeClass?, horizontal: UserInterfaceSizeClass?) -> Bool {
        vertical == .compact || (vertical == .regular && horizontal == .regular)
    }

    var body: some View {
        Group {
            if Self.isSideBySide(vertical: verticalSizeClass, horizontal: horizontalSizeClass) {
                HStack(alignment: .top, spacing: .padding16) {
                    StoryMediaView(vm: vm)
                    texts
                }
            } else {
                VStack(alignment: .leading, spacing: .padding16) {
                    StoryMediaView(vm: vm)
                        .padding(.horizontal, .padding16)
                    texts
                        .withSectionPadding()
                        // The section's own padding is turned off above, so it is only skipped for the media
                        .hWithoutHorizontalPadding(.none)
                }
            }
        }
        .frame(maxWidth: .infinity)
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
