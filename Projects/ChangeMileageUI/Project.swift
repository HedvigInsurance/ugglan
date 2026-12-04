import ProjectDescription
import ProjectDescriptionHelpers

let project = Project.framework(
    name: "ChangeMileageUI",
    targets: Set([.framework]),
    projects: ["hCore", "hCoreUI", "ChangeMileageCore"],
    sdks: []
)
