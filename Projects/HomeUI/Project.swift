import ProjectDescription
import ProjectDescriptionHelpers

let project = Project.framework(
    name: "HomeUI",
    targets: Set([.framework, .tests]),
    projects: [
        "hCore", "hCoreUI", "HomeCore", "AddonsCore", "TerminateContractsCore", "TerminateContractsUI",
        "PaymentCore", "PaymentUI", "ChatUI", "ClaimsCore", "ClaimsUI", "SubmitClaimChat", "CrossSellCore",
        "CrossSellUI",
        "EditStakeholdersCore",
        "EditStakeholdersUI", "ChangeTierCore", "ChangeTierUI", "ContractsCore", "ContractsUI",
        "YearInReviewCore",
    ],
    sdks: [],
    sharedTestSources: [
        "Projects/HomeCore/Tests/MockData.swift",
        "Projects/HomeCore/Tests/MockFeatureFlagsClient.swift",
        "Projects/HomeCore/Tests/MockPuppyGuideClient.swift",
    ]
)
