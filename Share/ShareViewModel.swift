import Combine
import Foundation

@MainActor
final class ShareViewModel: ObservableObject {
    @Published var text = ""
    @Published var sourceLanguage: String? = nil
    @Published var targetLanguage = "en"
    @Published var mode: TranslationMode = .offline
    @Published var sessionAPIKey = ""
    @Published var rememberKey = false
    @Published var freeModel = OnlineTranslationClient.defaultFreeModel
    @Published private(set) var hasSavedAPIKey = false
    @Published private(set) var keychainWarning = false
    @Published private(set) var output = ""
    @Published private(set) var inputError: ShareInputError?
    @Published private(set) var translationError: TranslationError?
    @Published private(set) var isLoading = false
    @Published private(set) var isTranslating = false
    @Published private(set) var needsLanguageDownload = false

    private let loader: ShareInputLoader
    private let onlineClient: OnlineTranslationClient
    private let keychain: KeychainStore
    private var didLoad = false
    private var isCancelled = false

    init(
        loader: ShareInputLoader? = nil,
        onlineClient: OnlineTranslationClient = OnlineTranslationClient(),
        keychain: KeychainStore = KeychainStore(service: "com.lapulya.translator.share")
    ) {
        self.loader = loader ?? ShareInputLoader()
        self.onlineClient = onlineClient
        self.keychain = keychain
        do {
            hasSavedAPIKey = try keychain.loadAPIKey() != nil
        } catch {
            // Session-only online use is still possible.
            // Использование ключа только в текущем сеансе остаётся доступным.
            keychainWarning = true
        }
    }

    var isBusy: Bool { isLoading || isTranslating }

    func load(_ items: [NSExtensionItem]) async {
        guard !didLoad, !isCancelled else { return }
        didLoad = true
        isLoading = true
        defer { isLoading = false }
        do {
            let input = try await loader.load(items)
            let preview = try await loader.previewText(for: input)
            try Task.checkCancellation()
            guard !isCancelled else { return }
            text = preview
            inputError = nil
        } catch is CancellationError {
            return
        } catch {
            guard !isCancelled else { return }
            inputError = error as? ShareInputError ?? .unreadableAttachment
        }
    }

    func beginTranslation() -> TranslationRequest? {
        guard !isBusy, !isCancelled else { return nil }
        translationError = nil
        needsLanguageDownload = false
        let request = TranslationRequest(text: text, sourceLanguage: sourceLanguage, targetLanguage: targetLanguage)
        do {
            try request.validate()
            inputError = nil
            isTranslating = true
            output = ""
            return request
        } catch {
            translationError = error as? TranslationError ?? .offlineUnavailable
            return nil
        }
    }

    func showLanguageDownload() {
        guard !isCancelled else { return }
        needsLanguageDownload = true
    }

    func finish(_ result: TranslationResult) {
        guard !isCancelled else { return }
        output = result.text
        translationError = nil
        isTranslating = false
        needsLanguageDownload = false
    }

    func fail(_ error: Error, offline: Bool) {
        guard !isCancelled else { return }
        translationError = error as? TranslationError ?? (offline ? .offlineUnavailable : .networkUnavailable)
        isTranslating = false
        needsLanguageDownload = false
    }

    func translateOnline(_ request: TranslationRequest) async {
        guard isTranslating, !isCancelled, mode == .online else { return }
        defer { sessionAPIKey = "" }
        do {
            let key: String
            let temporaryKey = sessionAPIKey.trimmingCharacters(in: .whitespacesAndNewlines)
            if !temporaryKey.isEmpty {
                key = temporaryKey
                if rememberKey {
                    do {
                        try keychain.saveAPIKey(temporaryKey)
                        hasSavedAPIKey = true
                        keychainWarning = false
                    } catch {
                        keychainWarning = true
                    }
                }
            } else {
                guard let storedKey = try keychain.loadAPIKey() else {
                    throw TranslationError.missingAPIKey
                }
                key = storedKey
            }
            let model = freeModel.trimmingCharacters(in: .whitespacesAndNewlines)
            let result = try await onlineClient.translate(request, apiKey: key, model: model)
            try Task.checkCancellation()
            finish(result)
        } catch {
            fail(error, offline: false)
        }
    }

    func removeSavedKey() {
        do {
            try keychain.removeAPIKey()
            hasSavedAPIKey = false
            keychainWarning = false
        } catch {
            keychainWarning = true
        }
    }

    func cancel() {
        isCancelled = true
        sessionAPIKey = ""
        isLoading = false
        isTranslating = false
        needsLanguageDownload = false
    }
}
