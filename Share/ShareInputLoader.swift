import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

enum ShareInput {
    case text(String)
    case image(CGImage)
}

enum ShareInputError: Error, Equatable {
    case unsupportedAttachment
    case unreadableAttachment
    case emptyText
    case emptyOCR
}

@MainActor
struct ShareInputLoader {
    private let ocr: OCRService
    private let maximumImageBytes = 24 * 1024 * 1024
    private let maximumImageDimension = 2560

    init(ocr: OCRService = OCRService()) {
        self.ocr = ocr
    }

    /// The user sees the first usable plain text or one image before translating.
    /// Пользователь видит первый доступный текст или изображение до перевода.
    func load(_ items: [NSExtensionItem]) async throws -> ShareInput {
        try Task.checkCancellation()
        let providers = items.flatMap { $0.attachments ?? [] }
        var supportedAttachment = false
        var sawEmptyText = false

        // Plain text providers represent an explicit text share.
        // Отдельное текстовое вложение имеет приоритет.
        for provider in providers {
            guard provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) else { continue }
            supportedAttachment = true
            let identifier = provider.registeredTypeIdentifiers.first {
                UTType($0)?.conforms(to: .plainText) == true
            } ?? UTType.plainText.identifier
            do {
                if let text = try await loadPlainText(provider, identifier: identifier) {
                    try Task.checkCancellation()
                    if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        return .text(text)
                    }
                    sawEmptyText = true
                }
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                try Task.checkCancellation()
                // Other supported representations can still be tried.
                // Можно попробовать другое поддерживаемое представление.
            }
        }

        // Images precede attributed metadata such as an image caption.
        // Изображение важнее метаданных или подписи вложения.
        for provider in providers {
            guard provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) else { continue }
            supportedAttachment = true
            let identifier = provider.registeredTypeIdentifiers.first {
                UTType($0)?.conforms(to: .image) == true
            } ?? UTType.image.identifier
            do {
                let data = try await loadData(provider, identifier: identifier)
                try Task.checkCancellation()
                let image = try decodeImage(data)
                return .image(image)
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                try Task.checkCancellation()
            }
        }

        for item in items {
            if let text = item.attributedContentText?.string {
                supportedAttachment = true
                if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    return .text(text)
                }
                sawEmptyText = true
            }
        }

        if sawEmptyText { throw ShareInputError.emptyText }
        if supportedAttachment { throw ShareInputError.unreadableAttachment }
        throw ShareInputError.unsupportedAttachment
    }

    func previewText(for input: ShareInput) async throws -> String {
        try Task.checkCancellation()
        switch input {
        case .text(let text):
            guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw ShareInputError.emptyText
            }
            return text
        case .image(let image):
            let recognized = try await ocr.recognize(image)
            guard !recognized.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw ShareInputError.emptyOCR
            }
            return recognized
        }
    }

    private func loadPlainText(_ provider: NSItemProvider, identifier: String) async throws -> String? {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<String?, Error>) in
            provider.loadItem(forTypeIdentifier: identifier, options: nil) { item, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if let text = item as? String {
                    continuation.resume(returning: text)
                } else if let text = item as? NSAttributedString {
                    continuation.resume(returning: text.string)
                } else if let data = item as? Data {
                    let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .utf16)
                    continuation.resume(returning: text)
                } else {
                    continuation.resume(returning: nil)
                }
            }
        }
    }

    private func loadData(_ provider: NSItemProvider, identifier: String) async throws -> Data {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Data, Error>) in
            provider.loadDataRepresentation(forTypeIdentifier: identifier) { data, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if let data {
                    continuation.resume(returning: data)
                } else {
                    continuation.resume(throwing: ShareInputError.unreadableAttachment)
                }
            }
        }
    }

    private func decodeImage(_ data: Data) throws -> CGImage {
        guard data.count <= maximumImageBytes,
              let source = CGImageSourceCreateWithData(
                data as CFData,
                [kCGImageSourceShouldCache: false] as CFDictionary
              ), CGImageSourceGetCount(source) > 0 else {
            throw ShareInputError.unreadableAttachment
        }

        // Decode only a bounded thumbnail, respecting EXIF orientation.
        // Ограничиваем размер декодирования и учитываем ориентацию EXIF.
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maximumImageDimension,
            kCGImageSourceShouldCacheImmediately: true
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            throw ShareInputError.unreadableAttachment
        }
        return image
    }
}
