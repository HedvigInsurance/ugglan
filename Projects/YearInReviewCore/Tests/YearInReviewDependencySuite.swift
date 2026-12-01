import Testing

@Suite(.serialized)
struct YearInReviewDependencySuite {
    // Nested because these suites share the AppStateContainer stores and Dependencies.shared; .serialized only
    // orders a suite's own children.
}
