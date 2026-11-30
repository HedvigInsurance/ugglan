import ProjectDescription

extension ExecutionAction {
    /// `target` provides the build settings; it must be in the scheme's project and live in Projects/<Module>
    public static func graphQLCodegen(target: TargetReference) -> ExecutionAction {
        .executionAction(
            title: "Generate GraphQL code",
            // $SRCROOT is Projects/<Module>. Xcode ignores a failing pre-action; hGraphQL's "Check GraphQL code"
            // phase fails the build instead, pointing at this log.
            scriptText: """
                cd "$SRCROOT/../.." && mkdir -p build/codegen && scripts/codegen.sh > build/codegen/codegen.log 2>&1
                """,
            target: target
        )
    }
}

extension TargetScript {
    /// Fails the hGraphQL build when the pre-action didn't generate the GraphQL code or it's out of date
    static let checkGraphQLCodegen = TargetScript.pre(
        path: .relativeToRoot("scripts/codegen.sh"),
        arguments: ["--check"],
        name: "Check GraphQL code",
        basedOnDependencyAnalysis: false
    )
}
