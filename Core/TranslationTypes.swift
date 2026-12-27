import Foundation

struct TranslationRequest: Equatable, Sendable {
    let text: String
    let sourceLanguage: String?
    let targetLanguage: String

    func validate() throws {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw TranslationError.emptyInput
        }
        guard !targetLanguage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw TranslationError.unsupportedLanguage
        }
        if let sourceLanguage, sourceLanguage == targetLanguage {
            throw TranslationError.sameLanguage
        }
    }
}

enum TranslationMode: String, CaseIterable, Identifiable {
    case offline
    case online

    var id: String { rawValue }
}

struct TranslationResult: Equatable, Sendable {
    let text: String
}

enum TranslationError: Error, Equatable, Sendable {
    case emptyInput
    case sameLanguage
    case unsupportedLanguage
    case missingAPIKey
    case paidModelNotAllowed
    case unauthorized
    case rateLimited
    case rateLimitedDetail(RateLimitDetails)
    case missingOutput
    case offlineUnavailable
    case networkUnavailable
    case serviceError(Int)
    case secureStorageUnavailable
}

struct RateLimitDetails: Equatable, Sendable {
    enum Origin: Equatable, Sendable {
        case provider
        case openRouter
        case unknown
    }

    let origin: Origin
    let retryAfterSeconds: Int?
    let retryNotAdvised: Bool

    /// Only typed diagnostic values can reach the interface, never the API response body.
    /// Интерфейс получает только типизированные сведения об ошибке, не тело ответа API.
    func message(english: Bool) -> String {
        let cause: String
        switch origin {
        case .provider:
            cause = english
                ? "429: The free model provider is temporarily rate-limited. Your key may still be valid."
                : "429: Поставщик бесплатной модели временно ограничил запросы. Ваш ключ может быть действителен."
        case .openRouter:
            cause = english
                ? "429: OpenRouter limited the request. Check your account limits."
                : "429: OpenRouter ограничил запрос. Проверьте лимиты аккаунта."
        case .unknown:
            cause = english
                ? "429: Request limited; the source is unknown."
                : "429: Запрос ограничен, источник неизвестен."
        }
        if retryNotAdvised {
            return cause + (english
                ? " Do not retry the same request; shorten the source text."
                : " Не повторяйте тот же запрос; сократите исходный текст.")
        }
        if let seconds = retryAfterSeconds {
            return cause + (english
                ? " Wait at least \(seconds) s before retrying."
                : " Подождите не менее \(seconds) с перед повтором.")
        }
        return cause + (english
            ? " Try again later, or use offline translation."
            : " Повторите позже или используйте офлайн-перевод.")
    }
}

struct TranslationLanguage: Identifiable, Hashable {
    let id: String
    let russianName: String
    let englishName: String

    static let available: [Self] = [
        .init(id: "ru", russianName: "Русский", englishName: "Russian"),
        .init(id: "en", russianName: "Английский", englishName: "English"),
        .init(id: "de", russianName: "Немецкий", englishName: "German"),
        .init(id: "fr", russianName: "Французский", englishName: "French"),
        .init(id: "es", russianName: "Испанский", englishName: "Spanish"),
        .init(id: "it", russianName: "Итальянский", englishName: "Italian"),
        .init(id: "pt", russianName: "Португальский", englishName: "Portuguese"),
        .init(id: "ja", russianName: "Японский", englishName: "Japanese"),
        .init(id: "ko", russianName: "Корейский", englishName: "Korean"),
        .init(id: "zh-Hans", russianName: "Китайский (упрощённый)", englishName: "Chinese (Simplified)")
    ]
}
