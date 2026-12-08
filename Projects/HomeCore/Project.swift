import ProjectDescription
import ProjectDescriptionHelpers

let project = Project.framework(
    name: "HomeCore",
    targets: Set([.framework, .tests]),
    projects: ["hCore", "ClaimsCore", "CrossSellCore"],
    sdks: []
)
