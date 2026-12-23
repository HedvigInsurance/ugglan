import ChatCore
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
            // On iOS 26+ the controls float as glass over the messages, with no divider above them.
            if #unavailable(iOS 26.0) {
                Rectangle().fill(hBorderColor.primary).frame(height: 1)
            }
            controlsContainer {
                HStack(alignment: .bottom) {
                    addFilesButton
                    inputField
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.bottom, .padding8)
            .padding(.horizontal, .padding16)
            .animation(.easeInOut(duration: 0.2), value: vm.inputText)
        }
        .releasesKeyboardRetentionOnDeinit()
        .detent(presented: $vm.showBottomMenu) {
            ChatAttachmentSheet(vm: vm)
                .navigationTitle(L10n.fileUploadUploadFiles)
                .embededInNavigation(tracking: String(describing: ChatAttachmentSheet.self))
        }
    }

    private var addFilesButton: some View {
        Button {
            vm.showBottomMenu = true
        } label: {
            hCoreUIAssets.plus.view
                .resizable()
                .frame(width: 24, height: 24)
                .rotationEffect(vm.showBottomMenu ? .degrees(45) : .zero)
                .animation(.spring(duration: 0.3), value: vm.showBottomMenu)
                .foregroundColor(hTextColor.Opaque.primary)
                .padding(.horizontal, .padding10)
        }
        .frame(width: 48, height: 48)
        .chatInputControlBackground(interactive: true)
        // Resolves the label's geometry together with the button's, so the icon moves with
        // its background instead of animating to its new position on its own.
        .geometryGroup()
        .accessibilityValue(
            vm.showBottomMenu ? L10n.generalCloseButton : L10n.ClaimStatus.UploadedFiles.uploadButton
        )
    }

    private var inputField: some View {
        HStack(alignment: .center, spacing: 0) {
            TextField(L10n.chatInputPlaceholder, text: $vm.inputText, axis: .vertical)
                .modifier(hFontModifier(style: .body1))
                .foregroundColor(hTextColor.Opaque.primary)
                .tint(hTextColor.Opaque.primary)
                .lineLimit(1...5)
                .focused($isInputFocused)
                .accessibilityFocused(a11yFocus)
                .padding(.horizontal, .padding8)
                .padding(.vertical, .padding8)
                .frame(minHeight: 40)
                .onChange(of: isInputFocused) { _, newValue in
                    vm.keyboardIsShown = newValue
                }
                .onChange(of: vm.keyboardIsShown) { _, newValue in
                    if isInputFocused != newValue {
                        isInputFocused = newValue
                    }
                }
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                Button {
                    vm.sendTextMessage()
                } label: {
                    hCoreUIAssets.arrowUp.view
                        .resizable()
                        .frame(width: 24, height: 24)
                        .padding(.padding6)
                        .foregroundColor(hTextColor.Opaque.primary.inverted)
                }
                .frame(width: 36, height: 36)
                .background { hBackgroundColor.primary.inverted }
                .clipShape(.circle)
                .geometryGroup()
                .accessibilityValue(L10n.voiceoverChatSendMessageButton)
                .padding(.padding6)
            }
        }
        .padding(.leading, .padding4)
        .chatInputControlBackground(interactive: false)
    }

    /// Groups the glass controls on iOS 26+ so they render and blend as one glass layer.
    @ViewBuilder
    private func controlsContainer(@ViewBuilder content: () -> some View) -> some View {
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: .padding8, content: content)
        } else {
            content()
        }
    }
}

extension View {
    /// Liquid Glass on iOS 26+, an opaque surface before. `interactive` makes the glass react to touches,
    /// for controls that are buttons themselves.
    @ViewBuilder
    fileprivate func chatInputControlBackground(interactive: Bool) -> some View {
        if #available(iOS 26.0, *) {
            // Clamped to half the height, so a single-line field is a capsule and a taller one keeps rounded corners.
            glassEffect(
                interactive ? .regular.interactive() : .regular,
                in: .rect(cornerRadius: .cornerRadiusXXL)
            )
        } else {
            background(hSurfaceColor.Opaque.primary)
                .clipShape(RoundedRectangle(cornerRadius: .cornerRadiusM))
        }
    }
}

/// The attachment menu the + button presents as a bottom sheet: camera, photo library, files and recent images.
private struct ChatAttachmentSheet: View {
    let vm: ChatInputViewModel

    var body: some View {
        hForm {
            hSection {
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
            }
            .sectionContainerStyle(.transparent)
        }
        .hFormContentPosition(.compact)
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
    var keyboardIsShown = false

    /// Presents the attachment menu as a bottom sheet. A keyboard that was up comes back once the sheet is closed.
    var showBottomMenu = false {
        didSet {
            guard showBottomMenu != oldValue else { return }
            if showBottomMenu {
                // Closed before the sheet is presented, so UIKit has no first responder to restore: it would bring the
                // keyboard back in the middle of the sheet's dismissal animation, which made the keyboard jump.
                restoresKeyboardAfterBottomMenu = keyboardIsShown
                keyboardIsShown = false
                UIApplication.shared.getWindow()?.endEditing(true)
            } else if restoresKeyboardAfterBottomMenu {
                restoresKeyboardAfterBottomMenu = false
                Task { [weak self] in
                    // A swipe or tap outside sets this once the sheet is gone; picking an attachment sets it first and
                    // the sheet then animates away, so wait for that before raising the keyboard.
                    for _ in 0..<20 where UIApplication.shared.getTopViewController()?.isBeingDismissed == true {
                        try? await Task.sleep(for: .milliseconds(50))
                    }
                    self?.keyboardIsShown = true
                }
            }
        }
    }
    @ObservationIgnored private var restoresKeyboardAfterBottomMenu = false

    @ObservationIgnored var imagesViewModel = ImagesViewModel()
    @ObservationIgnored var sendMessage: (_ message: Message) -> Void = { _ in }

    override init() {
        super.init()
        imagesViewModel.sendMessage = { [weak self] message in
            self?.showBottomMenu = false
            self?.sendMessage(message)
        }
    }

    /// Presents `picker` on top of the attachment sheet. The sheet closes once something is picked;
    /// cancelling the picker returns to the sheet.
    private func presentOverBottomMenu(_ picker: UIViewController) {
        UIApplication.shared.getTopViewController()?.present(picker, animated: true)
    }

    private func dismissPickerAndBottomMenu(_ picker: UIViewController) {
        picker.dismiss(animated: true) { [weak self] in
            self?.showBottomMenu = false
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
        presentOverBottomMenu(picker)
    }

    func openImagePicker() {
        var config = PHPickerConfiguration()
        config.filter = .any(of: [.images, .videos])
        config.selectionLimit = 5
        let picker = PHPickerViewController(configuration: config)
        picker.delegate = self
        picker.modalPresentationStyle = .overFullScreen
        presentOverBottomMenu(picker)
    }

    func openFilePicker() {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [UTType.item])
        picker.allowsMultipleSelection = true
        picker.delegate = self
        picker.modalPresentationStyle = .overFullScreen
        presentOverBottomMenu(picker)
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
        dismissPickerAndBottomMenu(picker)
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
        if results.isEmpty {
            picker.dismiss(animated: true)
        } else {
            dismissPickerAndBottomMenu(picker)
        }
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
        dismissPickerAndBottomMenu(controller)
    }
}
