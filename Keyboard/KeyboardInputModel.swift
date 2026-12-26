import Combine
import Foundation

enum KeyboardEntryMode: String, CaseIterable {
    case direct
    case compose
}

enum KeyboardFailure: Error, Equatable {
    case fullAccessRequired
    case consentRequired
    case emptyClipboardKey
    case translation(TranslationError)
}

@MainActor
final class KeyboardInputModel: ObservableObject {
    @Published private(set) var entryMode: KeyboardEntryMode = .direct
    @Published private(set) var buffer = ""
    @Published private(set) var translatedText = ""
    @Published var translationMode: TranslationMode = .offline { didSet { if oldValue != translationMode { onlineConsent = false } } }
    @Published var sourceLanguage: String? = nil { didSet { if oldValue != sourceLanguage { invalidateResult(); onlineConsent = false } } }
    @Published var targetLanguage = "en" { didSet { if oldValue != targetLanguage { invalidateResult(); onlineConsent = false } } }
    @Published var onlineConsent = false
    @Published var rememberKey = false
    @Published private(set) var hasFullAccess = false
    @Published private(set) var hasSessionKey = false
    @Published private(set) var hasSavedAPIKey = false
    @Published private(set) var keychainWarning = false
    @Published private(set) var isTranslating = false
    @Published private(set) var needsLanguageDownload = false
    @Published private(set) var failure: KeyboardFailure?

    private(set) var generation = UUID()
    private var sessionKey: String?
    private var pendingRequest: TranslationRequest?
    private var completedRequest: TranslationRequest?
    private let onlineClient: OnlineTranslationClient
    private let keychain: KeychainStore

    init(
        onlineClient: OnlineTranslationClient = OnlineTranslationClient(),
        keychain: KeychainStore = KeychainStore(service: "com.lapulya.translator.keyboard")
    ) {
        self.onlineClient = onlineClient
        self.keychain = keychain
        // No key loading while keyboard full access has not been granted.
        // Ключ не читается, пока нет полного доступа к клавиатуре.
    }

    var canInsertTranslation: Bool {
        guard entryMode == .compose, !isTranslating, !translatedText.isEmpty,
              let completedRequest else { return false }
        return completedRequest.text == buffer &&
            completedRequest.sourceLanguage == sourceLanguage &&
            completedRequest.targetLanguage == targetLanguage
    }

    func setEntryMode(_ mode: KeyboardEntryMode) {
        guard !isTranslating else { return }
        entryMode = mode
    }

    func typeKey(_ key: String, into hostInsert: (String) -> Void) {
        guard !isTranslating, !key.isEmpty else { return }
        switch entryMode {
        case .direct:
            // Direct typing never enters a translation buffer or sends data.
            // Обычный ввод не записывается в буфер и не отправляется в сеть.
            hostInsert(key)
        case .compose:
            buffer.append(key)
            onlineConsent = false
            invalidateResult()
        }
    }

    func deleteKey(_ hostDelete: () -> Void) {
        guard !isTranslating else { return }
        switch entryMode {
        case .direct:
            hostDelete()
        case .compose:
            guard !buffer.isEmpty else { return }
            buffer.removeLast()
            onlineConsent = false
            invalidateResult()
        }
    }

    func insertOriginal(_ hostInsert: (String) -> Void) {
        guard entryMode == .compose, !isTranslating, !buffer.isEmpty else { return }
        hostInsert(buffer)
        clearBuffer()
    }

    func insertTranslation(_ hostInsert: (String) -> Void) {
        guard canInsertTranslation else { return }
        hostInsert(translatedText)
        clearBuffer()
    }

    func beginTranslation() -> TranslationRequest? {
        guard entryMode == .compose, !isTranslating else { return nil }
        failure = nil
        needsLanguageDownload = false

        if translationMode == .online {
            guard hasFullAccess else {
                failure = .fullAccessRequired
                return nil
            }
            guard onlineConsent else {
                failure = .consentRequired
                return nil
            }
        }

        let request = TranslationRequest(text: buffer, sourceLanguage: sourceLanguage, targetLanguage: targetLanguage)
        do {
            try request.validate()
            invalidateResult()
            generation = UUID()
            pendingRequest = request
            isTranslating = true
            return request
        } catch {
            failure = .translation(error as? TranslationError ?? .offlineUnavailable)
            return nil
        }
    }

    func showLanguageDownload() {
        guard isTranslating else { return }
        needsLanguageDownload = true
    }

    func receiveTranslation(_ result: TranslationResult) {
        guard isTranslating, let request = pendingRequest else { return }
        isTranslating = false
        needsLanguageDownload = false
        pendingRequest = nil
        guard request.text == buffer,
              request.sourceLanguage == sourceLanguage,
              request.targetLanguage == targetLanguage else { return }
        translatedText = result.text
        completedRequest = request
        failure = nil
    }

    func fail(_ error: Error, offline: Bool) {
        guard isTranslating else { return }
        failure = .translation(error as? TranslationError ?? (offline ? .offlineUnavailable : .networkUnavailable))
        isTranslating = false
        needsLanguageDownload = false
        pendingRequest = nil
    }

    func updateFullAccess(_ allowed: Bool) {
        guard hasFullAccess != allowed else { return }
        hasFullAccess = allowed
        if allowed {
            do {
                hasSavedAPIKey = try keychain.loadAPIKey() != nil
                keychainWarning = false
            } catch {
                hasSavedAPIKey = false
                keychainWarning = true
            }
        } else {
            onlineConsent = false
            hasSavedAPIKey = false
            clearSessionKey()
            if isTranslating && translationMode == .online {
                generation = UUID()
                isTranslating = false
                needsLanguageDownload = false
                pendingRequest = nil
                failure = .fullAccessRequired
            }
        }
    }

    /// Called only from an explicit Paste Key button in the keyboard.
    /// Вызывается только после явного нажатия «Вставить ключ».
    func acceptPastedKey(_ key: String?) {
        guard hasFullAccess else {
            failure = .fullAccessRequired
            return
        }
        let cleaned = key?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !cleaned.isEmpty else {
            failure = .emptyClipboardKey
            return
        }
        sessionKey = cleaned
        hasSessionKey = true
        failure = nil
        if rememberKey {
            do {
                try keychain.saveAPIKey(cleaned)
                hasSavedAPIKey = true
                keychainWarning = false
            } catch {
                keychainWarning = true
            }
        }
    }

    func removeSavedKey() {
        guard hasFullAccess else {
            failure = .fullAccessRequired
            return
        }
        do {
            try keychain.removeAPIKey()
            hasSavedAPIKey = false
            keychainWarning = false
        } catch {
            keychainWarning = true
        }
        clearSessionKey()
    }

    func translateOnline(_ request: TranslationRequest) async {
        guard isTranslating, pendingRequest == request, translationMode == .online else { return }
        guard hasFullAccess else {
            failWithKeyboardError(.fullAccessRequired)
            return
        }
        guard onlineConsent else {
            failWithKeyboardError(.consentRequired)
            return
        }
        let requestGeneration = generation
        defer {
            if generation == requestGeneration {
                onlineConsent = false
                clearSessionKey()
            }
        }
        do {
            let key: String
            if let sessionKey {
                key = sessionKey
            } else if let saved = try keychain.loadAPIKey() {
                key = saved
            } else {
                throw TranslationError.missingAPIKey
            }
            let result = try await onlineClient.translate(
                request,
                apiKey: key,
                model: OnlineTranslationClient.defaultFreeModel
            )
            try Task.checkCancellation()
            guard generation == requestGeneration, hasFullAccess, onlineConsent else { return }
            receiveTranslation(result)
        } catch {
            guard generation == requestGeneration else { return }
            fail(error, offline: false)
        }
    }

    func cancelTranslation() {
        generation = UUID()
        onlineConsent = false
        pendingRequest = nil
        isTranslating = false
        needsLanguageDownload = false
        clearSessionKey()
    }

    /// No composition text or consent is saved across keyboard sessions.
    /// Текст и согласие не сохраняются при закрытии клавиатуры.
    func endSession() {
        cancelTranslation()
        clearBuffer()
        onlineConsent = false
        entryMode = .direct
    }

    private func failWithKeyboardError(_ error: KeyboardFailure) {
        failure = error
        cancelTranslation()
    }

    private func invalidateResult() {
        translatedText = ""
        completedRequest = nil
    }

    private func clearBuffer() {
        onlineConsent = false
        buffer = ""
        invalidateResult()
        failure = nil
    }

    private func clearSessionKey() {
        sessionKey = nil
        hasSessionKey = false
    }
}
