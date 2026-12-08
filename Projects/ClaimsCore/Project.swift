import ProjectDescription
import ProjectDescriptionHelpers

let project = Project.framework(
    name: "ClaimsCore",
    targets: Set([.framework, .tests]),
    projects: ["hCore", "ChatCore", "CrossSellCore"],
    sdks: []
)
