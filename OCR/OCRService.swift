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
            try Task.checkCancellation()
            throw OCRError.recognitionFailed(String(describing: error))
        }

        try Task.checkCancellation()
        return Self.joinedText(from: observations)
    }

    /// Orders Vision observations top-to-bottom, then left-to-right.
    /// Vision uses a normalized space whose origin is the lower-left corner.
    static func joinedText(from observations: [RecognizedTextObservation]) -> String {
        // transcript is not present in the iOS 18 / Xcode 16 SDK.
        // В SDK iOS 18 / Xcode 16 нет свойства transcript.
        let lines: [OCRLine] = observations.compactMap { observation in
            guard let text = observation.topCandidates(1).first?.string else {
                return nil
            }
            return OCRLine(text: text, bounds: observation.boundingBox.cgRect)
        }
        return joinedText(from: lines)
    }

    // Define rows before sorting horizontally. Comparing every pair using a
    // tolerance is not transitive and can make .sorted depend on input order.
    static func joinedText(from lines: [OCRLine]) -> String {
        let cleaned = lines.compactMap { line -> OCRLine? in
            let text = line.text.trimmingCharacters(in: .whitespacesAndNewlines)
            return text.isEmpty ? nil : OCRLine(text: text, bounds: line.bounds)
        }
        let topDown = cleaned.sorted { lhs, rhs in
            if lhs.bounds.maxY != rhs.bounds.maxY {
                return lhs.bounds.maxY > rhs.bounds.maxY
            }
            if lhs.bounds.minX != rhs.bounds.minX {
                return lhs.bounds.minX < rhs.bounds.minX
            }
            return lhs.text < rhs.text
        }

        let tolerance: CGFloat = 0.015
        var rows: [[OCRLine]] = []
        for line in topDown {
            // Anchor to the highest line in the row, not the previous one.
            if let anchor = rows.last?.first,
               anchor.bounds.maxY - line.bounds.maxY <= tolerance {
                rows[rows.count - 1].append(line)
            } else {
                rows.append([line])
            }
        }

        return rows.flatMap { row in
            row.sorted { lhs, rhs in
                if lhs.bounds.minX != rhs.bounds.minX {
                    return lhs.bounds.minX < rhs.bounds.minX
                }
                if lhs.bounds.maxY != rhs.bounds.maxY {
                    return lhs.bounds.maxY > rhs.bounds.maxY
                }
                return lhs.text < rhs.text
            }.map(\.text)
        }.joined(separator: "\n")
    }

}

struct OCRLine {
    let text: String
    let bounds: CGRect
}
