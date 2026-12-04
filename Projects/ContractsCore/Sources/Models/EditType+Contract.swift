import EditStakeholdersCore
import Foundation
import hCore

@MainActor
extension EditType {
    public static func getTypes(for contract: Contract) -> [EditType] {
        var editTypes: [EditType] = []

        if contract.supportsChangeMileage && Dependencies.featureFlags().isChangeMileageEnabled {
            editTypes.append(.changeMileage)
        }

        if contract.supportsChangeTier {
            editTypes.append(.changeTier)
        }

        if contract.supportsCoInsured {
            editTypes.append(.coInsured)
        }

        if contract.supportsCoOwners {
            editTypes.append(.coOwners)
        }

        if contract.supportsAddonRemoval {
            editTypes.append(.removeAddons)
        }

        // The move button on the contract details is replaced by the withdrawal button, so moving is offered here
        if contract.supportsWithdrawal, contract.supportsAddressChange, !contract.isTerminated {
            editTypes.append(.changeAddress)
        }

        if contract.supportsTermination {
            editTypes.append(.cancellation)
        }

        return editTypes
    }
}

extension Contract {
    public var supportsAddonRemoval: Bool {
        addonsInfo?.existingAddons.contains(where: { $0.isRemovable && $0.endDate == nil }) ?? false
    }
}
