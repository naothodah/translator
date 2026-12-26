import Foundation
import SwiftUI

@MainActor
final class TranslationViewModel: ObservableObject {
    @Published var text = ""
    @Published var sourceLanguage: String? = nil
    @Published var targetLanguage = "en"
    @Published var mode: TranslationMode = .offline
    @Published private(set) var output = ""
    @Published private(set) var error: TranslationError?
    @Published private(set) var isBusy = false
    @Published private(set) var needsLanguageDownload = false
    @Published private(set) var hasAPIKey = false

    private let onlineClient: OnlineTranslationClient
    private let keychain: KeychainStore
    private let defaults: UserDefaults

    init(
        onlineClient: OnlineTranslationClient = OnlineTranslationClient(),
        keychain: KeychainStore = KeychainStore(),
        defaults: UserDefaults = .standard
    ) {
        self.onlineClient = onlineClient
        self.keychain = keychain
        self.defaults = defaults
        refreshKeyStatus()
    }

    var model: String {
        defaults.string(forKey: "openrouterFreeModel") ?? OnlineTranslationClient.defaultFreeModel
    }

    func refreshKeyStatus() {
        do {
            hasAPIKey = try keychain.loadAPIKey() != nil
        } catch {
            hasAPIKey = false
            self.error = .secureStorageUnavailable
        }
    }

    func saveSettings(apiKey: String, freeModel: String) throws {
        let normalizedModel = freeModel.trimmingCharacters(in: .whitespacesAndNewlines)
        guard OnlineTranslationClient.isFreeModel(normalizedModel) else {
            throw TranslationError.paidModelNotAllowed
        }
        if !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            try keychain.saveAPIKey(apiKey)
            hasAPIKey = true
        }
        defaults.set(normalizedModel, forKey: "openrouterFreeModel")
    }

    func deleteAPIKey() throws {
        try keychain.removeAPIKey()
        hasAPIKey = false
    }

    func begin() -> TranslationRequest? {
        guard !isBusy else { return nil }
        let request = TranslationRequest(text: text, sourceLanguage: sourceLanguage, targetLanguage: targetLanguage)
        error = nil
        needsLanguageDownload = false
        do {
            try request.validate()
            isBusy = true
            output = ""
            return request
        } catch {
            self.error = error as? TranslationError ?? .offlineUnavailable
            return nil
        }
    }

    func showLanguageDownload() { needsLanguageDownload = true }

    func finish(_ result: TranslationResult) {
        output = result.text
        error = nil
        isBusy = false
        needsLanguageDownload = false
    }

    func fail(_ error: Error, offline: Bool) {
        self.error = error as? TranslationError ?? (offline ? .offlineUnavailable : .networkUnavailable)
        isBusy = false
        needsLanguageDownload = false
    }

    func translateOnline(_ request: TranslationRequest) async {
        do {
            guard let key = try keychain.loadAPIKey() else {
                throw TranslationError.missingAPIKey
            }
            finish(try await onlineClient.translate(request, apiKey: key, model: model))
        } catch {
            fail(error, offline: false)
        }
    }
}
