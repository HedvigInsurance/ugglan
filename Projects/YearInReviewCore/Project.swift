import ProjectDescription
import ProjectDescriptionHelpers

let project = Project.framework(
    name: "YearInReviewCore",
    targets: Set([.framework, .tests]),
    projects: ["hCore"],
    sdks: []
)
