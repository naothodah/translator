import Foundation
import Translation

@MainActor
struct AppleTranslationAdapter {
    static func configuration(for request: TranslationRequest) -> TranslationSession.Configuration {
        TranslationSession.Configuration(
            source: request.sourceLanguage.map { Locale.Language(identifier: $0) },
            target: Locale.Language(identifier: request.targetLanguage)
        )
    }

    func translate(
        _ request: TranslationRequest,
        using session: TranslationSession,
        onDownloadNeeded: () -> Void
    ) async throws -> TranslationResult {
        try request.validate()
        let availability = LanguageAvailability()
        let target = Locale.Language(identifier: request.targetLanguage)
        let status: LanguageAvailability.Status

        if let source = request.sourceLanguage {
            status = await availability.status(from: Locale.Language(identifier: source), to: target)
        } else {
            status = try await availability.status(for: request.text, to: target)
        }

        switch status {
        case .installed:
            break
        case .supported:
            // Apple requests permission to download language assets if required.
            onDownloadNeeded()
        case .unsupported:
            throw TranslationError.unsupportedLanguage
        @unknown default:
            throw TranslationError.offlineUnavailable
        }

        let response = try await session.translate(request.text)
        guard !response.targetText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw TranslationError.missingOutput
        }
        return TranslationResult(text: response.targetText)
    }
}
