import PDFKit
import SwiftUI
import hCore
import hCoreUI

/// Renders the first page of a PDF chat attachment, falling back to `placeholder` while loading or on failure.
struct ChatPDFThumbnailView<Placeholder: View>: View {
    let file: File
    let size: CGSize
    @ViewBuilder let placeholder: () -> Placeholder
    @State private var thumbnail: UIImage?
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        Group {
            if let thumbnail {
                VStack(spacing: .padding4) {
                    Image(uiImage: thumbnail)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: size.width, height: size.height, alignment: .top)
                        .background(Color.white)
                        .clipShape(RoundedRectangle(cornerRadius: .cornerRadiusL))
                        .overlay {
                            RoundedRectangle(cornerRadius: .cornerRadiusL).stroke(hBorderColor.primary, lineWidth: 1)
                        }
                    if !file.name.isEmpty {
                        hText(file.name, style: .finePrint)
                            .foregroundColor(hTextColor.Opaque.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .frame(width: size.width)
                    }
                }
                .contentShape(Rectangle())
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(file.name.isEmpty ? L10n.voiceoverChatFile : file.name)
            } else {
                placeholder()
            }
        }
        .task(id: file.id) {
            thumbnail = nil
            thumbnail = await ChatPDFThumbnailCache.shared.thumbnail(for: file, size: size, scale: displayScale)
        }
    }
}

/// Generates and caches PDF first-page thumbnails so they aren't re-downloaded and re-rendered on every scroll.
actor ChatPDFThumbnailCache {
    static let shared = ChatPDFThumbnailCache()
    private let cache = NSCache<NSString, UIImage>()

    func thumbnail(for file: File, size: CGSize, scale: CGFloat) async -> UIImage? {
        let key = file.id as NSString
        if let cached = cache.object(forKey: key) {
            return cached
        }
        guard let data = await pdfData(for: file),
            let page = PDFDocument(data: data)?.page(at: 0)
        else { return nil }
        // Render at display scale so the thumbnail stays sharp.
        let image = page.thumbnail(
            of: CGSize(width: size.width * scale, height: size.height * scale),
            for: .mediaBox
        )
        cache.setObject(image, forKey: key)
        return image
    }

    private func pdfData(for file: File) async -> Data? {
        switch file.source {
        case let .data(data):
            return data
        case let .url(url, _):
            return try? await URLSession.shared.data(from: url).0
        case let .localFile(results):
            return try? await results?.itemProvider.getData().data
        }
    }
}
