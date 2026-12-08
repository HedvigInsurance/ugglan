import ProjectDescription
import ProjectDescriptionHelpers

let project = Project.framework(
    name: "ProfileCore",
    targets: Set([.framework, .tests]),
    projects: ["hCore"],
    sdks: []
)
