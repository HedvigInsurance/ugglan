import AppStateContainer
import HomeCore
import PaymentCore
import hCore

extension HomeStore {
    /// Derived rather than stored so it is current as soon as `quickActions` or the payment data changes.
    public var homeQuickActions: [HomeQuickAction] {
        let paymentStore: PaymentStore = globalAppStateContainer.get()
        let editActions = quickActions.editInsuranceActions
        let tiles: [HomeQuickAction?] = [
            homeEditInsuranceActions(from: editActions).map(HomeQuickAction.editInsurance),
            quickActions.contains(.changeAddress) ? HomeQuickAction.changeAddress : nil,
            quickActions.contains(.travelInsurance) ? HomeQuickAction.travelCertificate : nil,
            quickActions.sickAbroadDeflection.map(HomeQuickAction.sickAbroad),
            editActions?.quickActions.contains(.upgradeCoverage) == true ? HomeQuickAction.upgradeCoverage : nil,
            HomeQuickAction.inviteFriend,
            paymentStore.paymentData != nil ? HomeQuickAction.upcomingPayment : nil,
        ]
        return tiles.compactMap { $0 }
    }

    /// Only the Home tile drops cancellation behind the flag; Help Center keeps the full list. Nil when nothing is
    /// left, so the tile hides instead of opening an empty sheet.
    private func homeEditInsuranceActions(
        from editActions: EditInsuranceActionsWrapper?
    ) -> EditInsuranceActionsWrapper? {
        guard let editActions else { return nil }
        guard Dependencies.featureFlags().isCancelInsuranceHiddenFromHomeScreen else { return editActions }
        let visibleActions = editActions.quickActions.filter { $0 != .cancellation }
        return visibleActions.isEmpty ? nil : EditInsuranceActionsWrapper(quickActions: visibleActions)
    }
}
