import ProjectDescription
import ProjectDescriptionHelpers

let project = Project.framework(
    name: "PaymentUI",
    targets: Set([.framework, .tests]),
    projects: ["hCore", "hCoreUI", "PaymentCore", "CampaignCore", "CampaignUI"],
    sdks: [],
    sharedTestSources: ["Projects/PaymentCore/Tests/PaymentMockData.swift"]
)
