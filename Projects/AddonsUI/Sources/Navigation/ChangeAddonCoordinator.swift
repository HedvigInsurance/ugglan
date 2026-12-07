import AddonsCore
import Foundation
import SwiftUI
import hCore
import hCoreUI

private struct ChangeAddonCoordinator: ViewModifier {
    let service = AddonsService()

    @Binding fileprivate var input: ChangeAddonInput?
    @Binding fileprivate var options: DetentPresentationOption

    @State private var offerInput: OfferInput?
    @State private var deflect: AddonDeflect?
    @State private var multipleContractsInput: ChangeAddonInput?

    public func body(content: Content) -> some View {
        content
            .modally(item: $multipleContractsInput, options: $options) { ChangeAddonNavigation(input: $0) }
            .modally(item: $offerInput, options: $options) {
                ChangeAddonNavigation(
                    offer: $0.offer,
                    preselectedAddonTitle: $0.preselectedAddonTitle,
                    analyticsOrigin: $0.analyticsOrigin
                )
            }
            .detent(item: $deflect) { DeflectView(deflect: $0) }
            .onChange(of: input) { _, input in
                guard let input else { return }
                guard let contractInfos = input.contractInfos, let contractInfo = contractInfos.first else {
                    self.input = nil
                    return
                }

                if contractInfos.count > 1 {
                    multipleContractsInput = input
                    self.input = nil
                    return
                }

                Task {
                    do {
                        let data = try await service.getAddonOffer(
                            contractInfo: contractInfo,
                            source: input.addonSource
                        )
                        withAnimation(.easeInOut(duration: 0.2)) {
                            self.input = nil
                            switch data {
                            case .deflect(let deflect): self.deflect = deflect
                            case .offer(let offer):
                                self.offerInput = .init(offer, input.preselectedAddonTitle, input.analyticsOrigin)
                            }
                        }
                    } catch {
                        self.input = nil
                        Toasts.shared.displayToastBar(toast: .init(type: .error, text: error.localizedDescription))
                    }
                }
            }
    }
}

extension View {
    public func handleAddons(
        input: Binding<ChangeAddonInput?>,
        options: Binding<DetentPresentationOption> = .constant(.alwaysOpenOnTop)
    ) -> some View {
        modifier(ChangeAddonCoordinator(input: input, options: options))
    }
}

struct OfferInput: Equatable, Identifiable {
    var id: UUID { offer.id }
    let offer: AddonOffer
    let preselectedAddonTitle: String?
    let analyticsOrigin: AddonAnalyticsOrigin?

    init(_ offer: AddonOffer, _ preselectedAddonTitle: String?, _ analyticsOrigin: AddonAnalyticsOrigin?) {
        self.offer = offer
        self.preselectedAddonTitle = preselectedAddonTitle
        self.analyticsOrigin = analyticsOrigin
    }
}
