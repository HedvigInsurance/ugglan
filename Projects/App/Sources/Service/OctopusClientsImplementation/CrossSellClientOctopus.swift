import AddonsCore
import CrossSellCore
import Foundation
import hCore
import hGraphQL

class CrossSellClientOctopus: CrossSellClient {
    @Inject private var octopus: hOctopus
    @Inject private var addonClient: AddonsClient
    @Inject private var experimentProvider: ExperimentProvider

    func getCrossSell(source: CrossSellSource) async throws -> CrossSells {
        let experiments = await experimentProvider.activeExperiments()
        let query = OctopusGraphQL.CrossSellQuery(input: source.asGraphQLCrossSellInput(experiments: experiments))
        let crossSells = try await octopus.client.fetch(query: query)
        let otherCrossSells: [CrossSell] = crossSells.currentMember.crossSellV2.otherCrossSells.compactMap {
            CrossSell($0.fragments.crossSellFragment, source: source)
        }
        let recommendedCrossSell: RecommendedCrossSell? = {
            // Addon recommendations take priority: the backend returns at most one of them and only
            // for the contract in `input.contractId`, so a present addon is the single recommendation.
            if let addon = crossSells.currentMember.crossSellV2.recommendedAddon {
                return .addon(AddonCrossSell(addon, source: source))
            }
            if let crossSellFragment = crossSells.currentMember.crossSellV2.recommendedCrossSell,
                let crossSell = CrossSell(crossSellFragment, source: source)
            {
                return .insurance(crossSell)
            }
            return nil
        }()
        return .init(recommended: recommendedCrossSell, others: otherCrossSells)
    }

    func getAddonBanners(source: AddonSource) async throws -> [AddonBanner] {
        try await addonClient.getAddonBanners(source: source)
    }
}

extension CrossSell {
    public init?(_ data: OctopusGraphQL.CrossSellFragment, source: CrossSellSource) {
        self.init(
            id: data.id,
            source: source,
            title: data.title,
            description: data.description,
            buttonTitle: data.buttonTitle,
            webActionURL: data.storeUrl,
            imageUrl: URL(string: data.pillowImageSmall.src),
            buttonDescription: ""
        )
    }

    public init?(
        _ data: OctopusGraphQL.CrossSellQuery.Data.CurrentMember.CrossSellV2.RecommendedCrossSell,
        source: CrossSellSource
    ) {
        let crossSellFragment = data.crossSell.fragments.crossSellFragment
        self.init(
            id: crossSellFragment.id,
            source: source,
            title: crossSellFragment.title,
            description: crossSellFragment.description,
            buttonTitle: crossSellFragment.buttonTitle,
            webActionURL: crossSellFragment.storeUrl,
            bannerText: data.bannerText,
            buttonText: data.buttonText,
            discountText: data.discountText,
            imageUrl: URL(string: crossSellFragment.pillowImageLarge.src),
            buttonDescription: data.buttonDescription,
            discountPercent: data.discountPercent,
            leftImage: URL(string: data.backgroundPillowImages?.leftImage.src),
            rightImage: URL(string: data.backgroundPillowImages?.rightImage.src),
            numberOfEligibleContracts: data.numberOfEligibleContracts
        )
    }
}

extension AddonCrossSell {
    init(
        _ data: OctopusGraphQL.CrossSellQuery.Data.CurrentMember.CrossSellV2.RecommendedAddon,
        source: CrossSellSource
    ) {
        self.init(
            id: data.id,
            source: source,
            title: data.title,
            description: data.description,
            buttonText: data.buttonText,
            deepLink: data.deepLink,
            bannerText: data.bannerText,
            benefits: data.benefits,
            imageUrl: URL(string: data.pillowImageLarge.src)
        )
    }
}

extension CrossSellSource {
    fileprivate func asGraphQLCrossSellInput(experiments: [Experiment]) -> OctopusGraphQL.CrossSellInput {
        .init(
            userFlow: .case(asGraphQLUserFlow),
            flowSource: GraphQLNullable(optionalValue: asGraphQLFlowSource.map { .case($0) }),
            experiments: experiments.map { .init(name: $0.name, variant: $0.variant) },
            contractId: GraphQLNullable(optionalValue: contractId),
            claimId: GraphQLNullable(optionalValue: claimId),
        )
    }

    private var asGraphQLUserFlow: OctopusGraphQL.UserFlow {
        switch self {
        case .homeXSell: .homeXSell
        case .closedClaim: .smartXSell
        case .changeTier: .smartXSell
        case .changeMileage: .smartXSell
        case .addon: .smartXSell
        case .movingFlow: .smartXSell
        case .home: .home
        case .insurances: .insurances
        case .onboarding: .onboarding
        case .inChat: .inChatXSell
        }
    }

    private var asGraphQLFlowSource: OctopusGraphQL.FlowSource? {
        switch self {
        case .homeXSell: nil
        case .closedClaim: .closedClaim
        case .changeTier: .changeTier
        case .changeMileage: .changeMileage
        case .addon: .addon
        case .movingFlow: .moving
        case .home: nil
        case .insurances: nil
        case .onboarding: nil
        case .inChat: nil
        }
    }

    private var contractId: String? {
        switch self {
        case let .changeTier(contractId), let .changeMileage(contractId), let .movingFlow(contractId): contractId
        case let .closedClaim(_, contractId): contractId
        case .homeXSell, .addon, .home, .insurances, .onboarding, .inChat: nil
        }
    }

    private var claimId: String? {
        if case let .closedClaim(claimId, _) = self { claimId } else { nil }
    }
}
