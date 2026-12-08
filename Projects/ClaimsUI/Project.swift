import ProjectDescription
import ProjectDescriptionHelpers

let project = Project.framework(
    name: "ClaimsUI",
    targets: Set([.framework]),
    projects: ["hCore", "hCoreUI", "ClaimsCore", "ChatCore"],
    sdks: []
)
