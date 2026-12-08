import ProjectDescription
import ProjectDescriptionHelpers

let project = Project.framework(
    name: "Profile",
    targets: Set([.framework, .tests]),
    projects: [
        "hCore", "hCoreUI", "HomeCore", "HomeUI", "ClaimsCore", "ClaimsUI", "ContractsCore", "TravelCertificateUI",
        "Market",
        "AuthenticationCore",
        "AuthenticationUI", "InsuranceEvidence",
    ],
    sdks: []
)
