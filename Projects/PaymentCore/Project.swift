import ProjectDescription
import ProjectDescriptionHelpers

let project = Project.framework(
    name: "PaymentCore",
    targets: Set([.framework, .tests]),
    projects: ["hCore", "CampaignCore"],
    sdks: []
)
