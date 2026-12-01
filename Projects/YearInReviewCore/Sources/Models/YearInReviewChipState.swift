public enum YearInReviewChipState {
    /// `UserDefaults` key for whether the member has opened Year in review from the Home chip, which then
    /// collapses to its star. Kept outside the app state so it outlives logout. Dev settings can toggle it.
    public static let hasSeenKey = "year_in_review_chip_tapped"
}
