import ProjectDescription
import ProjectDescriptionHelpers

let project = Project.framework(
    name: "Home",
    targets: Set([.framework, .tests]),
    projects: [
        "hCore", "hCoreUI", "AddonsCore", "TerminateContractsCore", "TerminateContractsUI",
        "PaymentCore", "PaymentUI", "ChatUI", "ClaimsCore", "ClaimsUI", "SubmitClaimChat", "CrossSellCore",
        "CrossSellUI",
        "EditStakeholdersCore",
        "EditStakeholdersUI", "ChangeTierCore", "ChangeTierUI", "ContractsCore", "ContractsUI",
    ],
    sdks: []
)
