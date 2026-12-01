import ProjectDescription
import ProjectDescriptionHelpers

let project = Project.framework(
    name: "YearInReviewUI",
    targets: Set([.framework, .tests]),
    projects: ["hCore", "hCoreUI", "YearInReviewCore"],
    sdks: []
)
