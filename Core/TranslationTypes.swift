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
    case missingOutput
    case offlineUnavailable
    case networkUnavailable
    case serviceError(Int)
    case secureStorageUnavailable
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
