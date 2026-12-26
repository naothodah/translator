import CoreGraphics
import Foundation
import Vision

/// Errors produced by on-device screenshot OCR.
public enum OCRError: Error, Equatable, Sendable {
    /// The image has no pixels to read.
    case invalidImage
    /// Vision failed while recognizing text. The associated value is a diagnostic description.
    case recognitionFailed(String)
}

/// On-device screenshot OCR backed by Apple Vision.
///
/// Recognition stays on the device: this type never opens a network connection
/// and never falls back to an online service. An image with no readable text
/// yields an empty string.
public struct OCRService: Sendable {
    public init() {}

    /// Recognizes text in `image` and returns lines in reading order.
    ///
    /// - Parameter image: A Core Graphics image, typically a screenshot or shared photo.
    /// - Returns: Recognized lines joined by `\n`, or `""` when Vision finds no text.
    /// - Throws: `CancellationError` if the surrounding task is cancelled,
    ///   `OCRError.invalidImage` for an empty image, or `OCRError.recognitionFailed`
    ///   when Vision cannot complete the request.
    public func recognize(_ image: CGImage) async throws -> String {
        try Task.checkCancellation()

        guard image.width > 0, image.height > 0 else {
            throw OCRError.invalidImage
        }

        var request = RecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.automaticallyDetectsLanguage = true
        request.recognitionLanguages = [
            Locale.Language(identifier: "ru-RU"),
            Locale.Language(identifier: "en-US"),
        ]

        let observations: [RecognizedTextObservation]
        do {
            observations = try await request.perform(on: image)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw OCRError.recognitionFailed(String(describing: error))
        }

        try Task.checkCancellation()
        return Self.joinedText(from: observations)
    }

    /// Orders Vision observations top-to-bottom, then left-to-right.
    /// Vision uses a normalized space whose origin is the lower-left corner.
    static func joinedText(from observations: [RecognizedTextObservation]) -> String {
        joinedText(from: observations.map {
            OCRLine(text: $0.transcript, bounds: $0.boundingBox.cgRect)
        })
    }

    // Extract the order logic for repeatable geometric tests independent of Vision.
    static func joinedText(from lines: [OCRLine]) -> String {
        let ordered = lines.sorted { lhs, rhs in
            let left = lhs.bounds
            let right = rhs.bounds
            let leftTop = left.maxY
            let rightTop = right.maxY
            if abs(leftTop - rightTop) > 0.015 {
                return leftTop > rightTop
            }
            return left.minX < right.minX
        }

        return ordered.compactMap { observation -> String? in
            let line = observation.text.trimmingCharacters(in: .whitespacesAndNewlines)
            return line.isEmpty ? nil : line
        }.joined(separator: "\n")
    }
}

struct OCRLine {
    let text: String
    let bounds: CGRect
}
