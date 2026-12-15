import ChatCore
import Combine
import Photos
import PhotosUI
import SwiftUI
@preconcurrency import UIKit
import hCore
import hCoreUI

struct ChatInputView: View {
    @State var vm: ChatInputViewModel
    // Attached to the text field rather than to this view: the body is a stack of a
    // divider and three controls, and a binding on the whole thing propagates to every
    // descendant, leaving the focused element unspecified.
    let a11yFocus: AccessibilityFocusState<Bool>.Binding
    @FocusState private var isInputFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            Rectangle().fill(hBorderColor.primary).frame(height: 1)
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    addFilesButton
                        .frame(maxHeight: .infinity)
                    inputField
                        .frame(maxHeight: .infinity)
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, .padding8)
                .padding(.horizontal, .padding16)
                .animation(.easeInOut(duration: 0.2), value: vm.inputText)

                if vm.showBottomMenu {
                    bottomMenu
                }
            }
        }
        .releasesKeyboardRetentionOnDeinit()
    }

    private var addFilesButton: some View {
        Button {
            if vm.keyboardIsShown {
                vm.showBottomMenu.toggle()
            } else {
                withAnimation {
                    vm.showBottomMenu.toggle()
                }
            }
        } label: {
            hCoreUIAssets.plus.view
                .resizable()
                .frame(width: 24, height: 24)
                .frame(maxHeight: .infinity)
                .rotationEffect(vm.showBottomMenu ? .degrees(45) : .zero)
                .foregroundColor(hTextColor.Opaque.primary)
                .padding(.horizontal, .padding10)
        }
        .background(hSurfaceColor.Opaque.primary)
        .clipShape(RoundedRectangle(cornerRadius: .cornerRadiusM))
        // Resolves the label's geometry together with the button's, so the icon moves with
        // its background instead of animating to its new position on its own.
        .geometryGroup()
        .accessibilityValue(
            vm.showBottomMenu ? L10n.generalCloseButton : L10n.ClaimStatus.UploadedFiles.uploadButton
        )
    }

    private var inputField: some View {
        HStack(alignment: .bottom, spacing: 0) {
            TextField(L10n.chatInputPlaceholder, text: $vm.inputText, axis: .vertical)
                .modifier(hFontModifier(style: .body1))
                .foregroundColor(hTextColor.Opaque.primary)
                .tint(hTextColor.Opaque.primary)
                .lineLimit(1...5)
                .focused($isInputFocused)
                .accessibilityFocused(a11yFocus)
                .padding(.horizontal, .padding8)
                .frame(minHeight: 40)
                .onChange(of: isInputFocused) { _, newValue in
                    vm.keyboardIsShown = newValue
                }
                .onChange(of: vm.keyboardIsShown) { _, newValue in
                    if isInputFocused != newValue {
                        isInputFocused = newValue
                    }
                }

            Button {
                vm.sendTextMessage()
            } label: {
                hCoreUIAssets.sendChat.view
                    .resizable()
                    .frame(width: 24, height: 24)
                    .padding(.padding8)
            }
            .frame(width: 44, height: 44)
            .accessibilityValue(L10n.voiceoverChatSendMessageButton)
        }
        .padding(.leading, .padding4)
        .background(hSurfaceColor.Opaque.primary)
        .clipShape(RoundedRectangle(cornerRadius: .cornerRadiusM))
    }

    private var bottomMenu: some View {
        HStack(spacing: .padding8) {
            VStack(spacing: .padding8) {
                bottomMenuItem(
                    with: hCoreUIAssets.camera.view,
                    action: {
                        vm.openCamera()
                    }
                )
                .accessibilityValue(L10n.voiceoverChatCamera)
                bottomMenuItem(
                    with: hCoreUIAssets.image.view,
                    action: {
                        vm.openImagePicker()
                    }
                )
                .accessibilityValue(L10n.voiceoverChatCameraroll)
                bottomMenuItem(
                    with: hCoreUIAssets.document.view,
                    action: {
                        vm.openFilePicker()
                    }
                )
                .accessibilityValue(L10n.voiceoverChatFiles)
            }
            ImagesView(vm: vm.imagesViewModel)
        }
        .transition(.move(edge: .bottom).combined(with: .opacity))
        .padding(.leading, .padding8)
    }

    private func bottomMenuItem(with image: Image, action: @escaping () -> Void) -> some View {
        Button {
            action()
        } label: {
            image
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: 24, height: 24)
                .foregroundColor(hFillColor.Opaque.primary)
                .padding(28)
                .background(hSurfaceColor.Opaque.primary)
                .clipShape(RoundedRectangle(cornerRadius: .cornerRadiusL))
        }
    }
}

#Preview {
    ChatInputViewPreview()
}

private struct ChatInputViewPreview: View {
    @AccessibilityFocusState private var a11yFocus: Bool

    var body: some View {
        VStack {
            Spacer()
            ChatInputView(vm: .init(), a11yFocus: $a11yFocus)
        }
    }
}

@MainActor
@Observable
class ChatInputViewModel: NSObject {
    var inputText: String = ""
    var keyboardIsShown = false {
        didSet {
            if keyboardIsShown {
                if showBottomMenu {
                    // The menu stays until the keyboard has slid up over it; see `observeKeyboardAppearance()`.
                    keyboardCoversBottomMenu = true
                    closeBottomMenuIfKeyboardNeverShows()
                } else {
                    showBottomMenu = false
                }
            }
        }
    }

    var showBottomMenu = false {
        didSet {
            if showBottomMenu {
                keyboardIsShown = false
                UIApplication.dismissKeyboard()
            }
        }
    }

    @ObservationIgnored var imagesViewModel = ImagesViewModel()
    @ObservationIgnored var sendMessage: (_ message: Message) -> Void = { _ in }
    /// True while the keyboard slides up over the open bottom menu. The chat screen ignores the keyboard
    /// meanwhile, so the input bar and the menu stay where they are instead of being pushed up with it.
    var keyboardCoversBottomMenu = false
    @ObservationIgnored private var keyboardCancellables = Set<AnyCancellable>()

    override init() {
        super.init()
        imagesViewModel.sendMessage = { [weak self] message in
            self?.sendMessage(message)
        }
        observeKeyboardAppearance()
    }

    /// When the bottom menu is open, the keyboard slides up over it and the menu is removed, without
    /// animation, once the keyboard has finished showing. The input bar then moves onto the keyboard
    /// in one step.
    private func observeKeyboardAppearance() {
        // Usually arrives before the focus change reaches `keyboardIsShown`, so the screen starts
        // ignoring the keyboard before it lays out for it.
        NotificationCenter.default
            .publisher(for: UIResponder.keyboardWillShowNotification)
            .sink { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, self.showBottomMenu, !self.keyboardCoversBottomMenu else { return }
                    self.keyboardCoversBottomMenu = true
                    self.closeBottomMenuIfKeyboardNeverShows()
                }
            }
            .store(in: &keyboardCancellables)

        NotificationCenter.default
            .publisher(for: UIResponder.keyboardDidShowNotification)
            .sink { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.closeBottomMenuUnderKeyboard()
                }
            }
            .store(in: &keyboardCancellables)
    }

    private func closeBottomMenuUnderKeyboard() {
        guard keyboardCoversBottomMenu else { return }
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            showBottomMenu = false
            keyboardCoversBottomMenu = false
        }
    }

    /// A safety net for a keyboard that never reports "did show" (e.g. with a hardware keyboard).
    private func closeBottomMenuIfKeyboardNeverShows() {
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            self?.closeBottomMenuUnderKeyboard()
        }
    }

    func sendTextMessage() {
        if inputText.count > 0, inputText.trimmingCharacters(in: .whitespacesAndNewlines).count > 0 {
            sendMessage(Message(type: .text(text: inputText, action: nil)))
            UIApplication.dismissKeyboard()
            inputText = ""
        }
    }

    func openCamera() {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = self
        picker.modalPresentationStyle = .overFullScreen
        UIApplication.shared.getTopViewController()?.present(picker, animated: true)
    }

    func openImagePicker() {
        var config = PHPickerConfiguration()
        config.filter = .any(of: [.images, .videos])
        config.selectionLimit = 5
        let picker = PHPickerViewController(configuration: config)
        picker.delegate = self
        picker.modalPresentationStyle = .overFullScreen
        UIApplication.shared.getTopViewController()?.present(picker, animated: true)
    }

    func openFilePicker() {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [UTType.item])
        picker.allowsMultipleSelection = true
        picker.delegate = self
        picker.modalPresentationStyle = .overFullScreen
        UIApplication.shared.getTopViewController()?.present(picker, animated: true)
    }
}

extension ChatInputViewModel: UIImagePickerControllerDelegate, UINavigationControllerDelegate {
    func imagePickerController(
        _ picker: UIImagePickerController,
        didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
    ) {
        if let image = info[.originalImage] as? UIImage,
            let data = image.jpegData(
                compressionQuality: 0.9,
                metadata: info[.mediaMetadata] as? [String: Any]
            )
        {
            let file = File(
                id: UUID().uuidString,
                size: 0,
                mimeType: .JPEG,
                name: "Camera shoot \(Date().displayDateWithTimeStamp).jpeg",
                source: .data(data: data)
            )
            sendMessage(.init(type: .file(file: file)))
        }
        picker.dismiss(animated: true)
    }
}

extension ChatInputViewModel: PHPickerViewControllerDelegate {
    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        picker.isEditing = false
        var files = [File]()

        for selectedItem in results {
            if selectedItem.itemProvider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
                let file = File(
                    id: UUID().uuidString,
                    size: 0,
                    mimeType: .JPEG,
                    name: "\(Date().displayDateWithTimeStamp).jpeg",
                    source: .localFile(results: selectedItem)
                )
                files.append(file)
            } else if selectedItem.itemProvider.hasItemConformingToTypeIdentifier(UTType.movie.identifier) {
                let file = File(
                    id: UUID().uuidString,
                    size: 0,
                    mimeType: .MOV,
                    name: "\(Date().displayDateWithTimeStamp).mov",
                    source: .localFile(results: selectedItem)
                )
                files.append(file)
            }
        }
        picker.dismiss(animated: true)
        for file in files {
            sendMessage(.init(type: .file(file: file)))
        }
    }
}

extension ChatInputViewModel: UIDocumentPickerDelegate {
    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        var files: [File] = []
        for url in urls {
            _ = url.startAccessingSecurityScopedResource()
            if let file = File(from: url) {
                files.append(file)
            }
            url.stopAccessingSecurityScopedResource()
        }
        for file in files {
            sendMessage(.init(type: .file(file: file)))
        }
        controller.dismiss(animated: true)
    }
}
