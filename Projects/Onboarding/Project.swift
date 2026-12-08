import ProjectDescription
import ProjectDescriptionHelpers

let project = Project.framework(
    name: "Onboarding",
    targets: Set([.framework, .tests]),
    projects: [
        "hCore", "hCoreUI", "ContractsCore", "ContractsUI", "EditStakeholdersCore", "EditStakeholdersUI",
        "PaymentCore", "PaymentUI", "Forever", "CrossSellCore", "CrossSellUI", "ProfileCore", "ProfileUI",
    ],
    sdks: []
)
