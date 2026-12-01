import AppStateContainer
import ClaimsCore
import HomeCore
import SwiftUI
@_spi(Advanced) import SwiftUIIntrospect
import YearInReviewCore
import hCore
import hCoreUI

struct HomeActionChips: View {
    @Environment(HomeNavigationViewModel.self) var navigationVm
    @AppObservedObject var store: ClaimsStore
    @AppObservedObject var featureFlags: FeatureFlagsStore
    @AppObservedObject var yearInReviewStore: YearInReviewStore

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            chipsRow
        }
        .scrollClipDisabled()
    }

    private var chipsRow: some View {
        hSection {
            HStack(spacing: .padding8) {
                HomeActionChip(title: L10n.HomeTab.claimButtonText, style: .filled) {
                    navigationVm.claimsAutomationStartInput = .init(type: store.startClaimType)
                }

                // The store leaves the stories empty when the flag is off, so this is the only check needed
                if !yearInReviewStore.stories.isEmpty {
                    YearInReviewChip(stories: yearInReviewStore.stories)
                }

                if !featureFlags.isDemoMode {
                    HomeActionChip(title: L10n.HomeTab.getHelp, style: .light) {
                        navigationVm.isHelpCenterPresented = true
                    }
                }

                HomeActionChip(title: L10n.dashboardOpenChat, style: .light) {
                    navigationVm.router.push(HomeRouterAction.inbox)
                }
            }
        }
        .sectionContainerStyle(.transparent)
        .padding(.vertical, .padding16)
    }
}

// MARK: - Year in review

/// Opens the Year in review stories. Shows a star and the title until the member has tapped it once,
/// then only the star.
private struct YearInReviewChip: View {
    @Environment(HomeNavigationViewModel.self) private var navigationVm
    let stories: [Story]
    @AppStorage(YearInReviewChipState.hasSeenKey) private var hasBeenTapped = false
    /// Set by the tap that opens the stories. The chip collapses once they close, when the member can
    /// see it, rather than underneath them.
    @State private var collapsesWhenStoriesClose = false

    var body: some View {
        HomeActionChip(
            title: L10n.yearInReviewTitle,
            style: .light,
            icon: hCoreUIAssets.star.view,
            showsTitle: !hasBeenTapped
        ) {
            collapsesWhenStoriesClose = !hasBeenTapped
            navigationVm.yearInReview = .init(stories: stories)
        }
        .onChange(of: navigationVm.yearInReview) { _, presented in
            guard presented == nil, collapsesWhenStoriesClose else { return }
            collapsesWhenStoriesClose = false
            Task {
                // Let the stories finish sliding away first.
                try? await Task.sleep(for: .seconds(0.4))
                withAnimation(HomeActionChip.resizeAnimation) { hasBeenTapped = true }
            }
        }
    }
}

// MARK: - Chip

/// One capsule chip of the row: Liquid Glass on iOS 26, an `hButton` before that.
private struct HomeActionChip: View {
    enum Style {
        case filled
        case light
    }

    /// Animates the chip's width when its title is shown or hidden.
    static let resizeAnimation: Animation = .spring(duration: 0.5, bounce: 0.2)

    let title: String
    let style: Style
    /// Drawn in amber before the title.
    var icon: Image?
    /// With this off only the icon is drawn, and the title is kept for VoiceOver.
    var showsTitle = true
    let action: () -> Void

    var body: some View {
        if #available(iOS 26.0, *) {
            glassButton
        } else {
            hButton(.medium, style == .filled ? .primary : .secondaryAlt, content: .init(title: title)) {
                action()
            }
            .hCustomButtonView {
                label
                    .padding(.horizontal, .padding4)
                    .padding(.top, .padding8)
                    .padding(.bottom, .padding6)
            }
            .hShadow(type: .light)
        }
    }

    @available(iOS 26.0, *)
    @ViewBuilder private var glassButton: some View {
        let button = Button(action: action) {
            label
                // The glass pads the sides more than the top and bottom; this evens them out so the
                // icon-only chip is round.
                .padding(.horizontal, showsTitle ? 0 : -.padding4)
        }
        .buttonBorderShape(.capsule)
        .controlSize(.large)

        switch style {
        case .filled:
            button
                .buttonStyle(.glassProminent)
                .tint(hFillColor.Opaque.primary)
        case .light:
            button
                .buttonStyle(.glass)
                .tint(hBackgroundColor.primary)
        }
    }

    private var label: some View {
        HStack(spacing: .padding4) {
            if let icon {
                icon
                    .resizable()
                    .frame(width: 20, height: 20)
                    .foregroundColor(hSignalColor.Amber.element)
                    .accessibilityHidden(true)
            }
            if showsTitle {
                hText(title, style: .body1)
                    .foregroundColor(style == .filled ? hTextColor.Opaque.negative : hTextColor.Opaque.primary)
                    // Never truncates while the chip resizes; it fades and shrinks into the icon instead.
                    .fixedSize()
                    .transition(Self.titleTransition)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
    }

    /// The title shrinks toward the icon as it goes, and grows back out of it when it returns.
    private static var titleTransition: AnyTransition {
        let shrink: AnyTransition = .opacity.combined(with: .scale(scale: 0.6, anchor: .leading))
        return .asymmetric(
            insertion: shrink.animation(resizeAnimation.delay(0.1)),
            removal: shrink.animation(.easeOut(duration: 0.15))
        )
    }
}

#Preview {
    HomeActionChips().environment(HomeNavigationViewModel())
}
