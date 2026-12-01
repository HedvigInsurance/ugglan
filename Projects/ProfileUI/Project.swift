import ProjectDescription
import ProjectDescriptionHelpers

let project = Project.framework(
    name: "ProfileUI",
    targets: Set([.framework, .tests]),
    projects: [
        "hCore", "hCoreUI", "ProfileCore", "HomeCore", "HomeUI", "ClaimsCore", "ClaimsUI", "ContractsCore",
        "TravelCertificateUI",
        "Market",
        "AuthenticationCore",
        "AuthenticationUI", "InsuranceEvidence", "YearInReviewCore",
    ],
    sdks: [],
    sharedTestSources: ["Projects/ProfileCore/Tests/MockData.swift"]
)
