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

/// Opens the Year in review stories. Always shows its star and title.
private struct YearInReviewChip: View {
    @Environment(HomeNavigationViewModel.self) private var navigationVm
    let stories: [Story]

    var body: some View {
        HomeActionChip(
            title: L10n.yearInReviewTitle,
            style: .light,
            icon: hCoreUIAssets.star.view
        ) {
            log.info("home year in review clicked")
            navigationVm.yearInReview = .init(stories: stories)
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

    let title: String
    let style: Style
    /// Drawn in amber before the title.
    var icon: Image?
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
            hText(title, style: .body1)
                .foregroundColor(style == .filled ? hTextColor.Opaque.negative : hTextColor.Opaque.primary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
    }
}

#Preview {
    HomeActionChips().environment(HomeNavigationViewModel())
}
