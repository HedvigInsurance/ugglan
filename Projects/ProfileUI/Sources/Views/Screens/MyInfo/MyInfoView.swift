import AppStateContainer
import Combine
import HomeCore
import ProfileCore
import SwiftUI
import hCore
import hCoreUI

public struct MyInfoView: View {
    @Environment(NavigationRouter.self) var router
    @State var vm: MyInfoViewModel
    let presentationMode: PresentationMode

    public init(presentationMode: PresentationMode = .navigation, fields: Fields = .all) {
        self.presentationMode = presentationMode
        _vm = State(initialValue: MyInfoViewModel(fields: fields))
    }

    public var body: some View {
        hForm {}
            .hFormAttachToBottom {
                hSection {
                    VStack(spacing: .padding16) {
                        VStack(spacing: .padding4) {
                            if vm.fields == .all {
                                InfoCard(text: L10n.profileMyInfoReviewInfoCard, type: .info)
                            }
                            emailField
                            if vm.fields == .all {
                                phoneNumberField
                            }

                            if let error = vm.error {
                                InfoCard(text: error, type: .error)
                            }
                        }
                        buttonView
                    }
                }
                .sectionContainerStyle(.transparent)
                .disabled(vm.viewState == .loading)
            }
            .hFormContentPosition(presentationMode == .sheet ? .compact : .top)
    }

    private var phoneNumberField: some View {
        hFloatingTextField(
            masking: .init(type: .digits),
            value: $vm.currentPhoneInput,
            placeholder: L10n.phoneNumberRowTitle,
            error: $vm.phoneError
        )
    }

    private var emailField: some View {
        hFloatingTextField(
            masking: .init(type: .email),
            value: $vm.currentEmailInput,
            placeholder: L10n.emailRowTitle,
            error: $vm.emailError
        )
    }

    private var buttonView: some View {
        VStack(spacing: .padding8) {
            hSaveButton(.primary) { [weak vm, weak router] in
                let success = await vm?.save() ?? false
                if success && presentationMode == .sheet {
                    router?.dismiss()
                }
            }
            .hButtonIsLoading(vm.viewState == .loading)
            .disabled(vm.disabledSaveButton)

            if presentationMode == .sheet {
                hCloseButton(.secondary) { router.dismiss() }
            }
        }
    }
}

extension MyInfoView {
    public enum PresentationMode {
        case navigation
        case sheet
    }

    public enum Fields {
        /// Email and phone number.
        case all
        /// Only the email; the phone number is sent unchanged.
        case emailOnly
    }
}

@MainActor
@Observable
public class MyInfoViewModel {
    private let profileService = ProfileService()
    @ObservationIgnored @AppState var profileStore: ProfileStore
    @ObservationIgnored @AppState var homeStore: HomeStore
    let fields: MyInfoView.Fields
    var currentPhoneInput: String = "" {
        didSet { scheduleValidation() }
    }
    var phoneError: String?
    var currentEmailInput: String = "" {
        didSet { scheduleValidation() }
    }
    var emailError: String?
    var error: String?
    var viewState: ProcessingState = .success
    var disabledSaveButton: Bool = false

    @ObservationIgnored private var cancellables = Set<AnyCancellable>()

    init(fields: MyInfoView.Fields = .all) {
        self.fields = fields
        let store: ProfileStore = globalAppStateContainer.get()
        currentPhoneInput = store.memberDetails?.phone ?? ""
        currentEmailInput = store.memberDetails?.email ?? ""
        isValid()
    }

    /// Validates after a short delay so the text field has time to clear its error for the new input first.
    private func scheduleValidation() {
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(50))
            self?.isValid()
        }
    }

    func isValid() {
        withAnimation {
            disabledSaveButton = !hasValidPhoneNumber || !hasValidEmail
        }
    }

    private var hasValidPhoneNumber: Bool {
        // Not editable when only editing the email, so it's sent as it is.
        if fields == .emailOnly { return true }
        return currentPhoneInput.isValidPhone && phoneError == nil
    }

    private var hasValidEmail: Bool {
        currentEmailInput != "" && emailError == nil
    }

    @MainActor
    func save() async -> Bool {
        withAnimation {
            error = nil
            viewState = .loading
        }

        do {
            try await validateAndUpdateContactInfo()
            withAnimation {
                viewState = .success
            }
            Toasts.success()
            Task { await homeStore.fetchMemberState() }
        } catch {
            if let error = error as? MyInfoSaveError {
                switch error {
                case .emailEmpty, .emailMalformed:
                    withAnimation {
                        self.emailError = error.localizedDescription
                    }
                case .phoneNumberEmpty, .phoneNumberMalformed:
                    withAnimation {
                        self.phoneError = error.localizedDescription
                    }
                case let .error(message):
                    withAnimation {
                        self.error = message
                    }
                }
                withAnimation {
                    viewState = .error(errorMessage: error.localizedDescription)
                }
            } else {
                viewState = .error(errorMessage: error.localizedDescription)
                self.error = error.localizedDescription
            }
            isValid()
            return false
        }
        return true
    }

    private func validateAndUpdateContactInfo() async throws {
        let isEmailOnly = fields == .emailOnly
        // When only editing the email the phone number is ignored and only the email is updated.
        if !isEmailOnly, currentPhoneInput.isEmpty {
            throw MyInfoSaveError.phoneNumberEmpty
        }
        if currentEmailInput.isEmpty {
            throw MyInfoSaveError.emailEmpty
        }
        if !Masking(type: .email).isValid(text: currentEmailInput) {
            throw MyInfoSaveError.emailMalformed
        }

        let newEmail: String
        if isEmailOnly {
            newEmail = try await profileService.update(email: currentEmailInput)
        } else {
            let updatedContactData = try await profileService.update(
                email: currentEmailInput,
                phone: currentPhoneInput
            )
            newEmail = updatedContactData.email
            profileStore.setMemberPhone(updatedContactData.phone)
        }
        profileStore.setMemberEmail(newEmail)
        NotificationCenter.default.post(name: .memberEmailUpdated, object: newEmail)
    }
}

#Preview {
    let store: ProfileStore = globalAppStateContainer.get()
    store.setMember(
        memberData: .init(
            id: "1",
            firstName: "Ma",
            lastName: "",
            phone: "",
            email: "sladjann@gmail.com",
            hasTravelCertificate: true,
            isContactInfoUpdateNeeded: true
        )
    )
    return NavigationView {
        MyInfoView()
    }
}
