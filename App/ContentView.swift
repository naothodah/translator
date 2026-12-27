import SwiftUI
import Translation
import UIKit

@MainActor
struct ContentView: View {
    @StateObject private var model = TranslationViewModel()
    @AppStorage("interfaceEnglish") private var interfaceEnglish = false
    @State private var configuration: TranslationSession.Configuration?
    @State private var offlineRequest: TranslationRequest?
    @State private var showSettings = false
    @State private var copied = false

    private func t(_ ru: String, _ en: String) -> String {
        interfaceEnglish ? en : ru
    }

    private func languageName(_ language: TranslationLanguage) -> String {
        interfaceEnglish ? language.englishName : language.russianName
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    controls
                        .disabled(model.isBusy)

                    VStack(alignment: .leading, spacing: 8) {
                        Text(t("Исходный текст", "Source text")).font(.headline)
                        TextEditor(text: $model.text)
                            .frame(minHeight: 140)
                            .padding(6)
                            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                            .accessibilityIdentifier("sourceText")
                            .disabled(model.isBusy)
                    }

                    if model.mode == .online {
                        Text(t(
                            "Текст будет отправлен OpenRouter только после нажатия «Перевести».",
                            "Your text is sent to OpenRouter only when you tap Translate."
                        ))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    } else {
                        Text(t(
                            "Текст переводится на устройстве. При первом использовании Apple может предложить загрузить языки.",
                            "Text is translated on-device. Apple may offer to download languages on first use."
                        ))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    }

                    Button(action: translate) {
                        HStack {
                            if model.isBusy { ProgressView() }
                            Text(t("Перевести", "Translate"))
                                .fontWeight(.semibold)
                                .frame(maxWidth: .infinity)
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(model.isBusy || model.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityIdentifier("translateButton")

                    if model.needsLanguageDownload {
                        Text(t("Следуйте запросу Apple для загрузки языков.", "Follow Apple's language download prompt."))
                            .font(.footnote)
                    }
                    if let error = model.error {
                        Text(errorMessage(error))
                            .foregroundStyle(.red)
                            .accessibilityIdentifier("translationError")
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        Text(t("Перевод", "Translation")).font(.headline)
                        Text(model.output.isEmpty ? t("Здесь появится перевод.", "Your translation appears here.") : model.output)
                            .foregroundStyle(model.output.isEmpty ? .secondary : .primary)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .accessibilityIdentifier("translationOutput")
                        if !model.output.isEmpty {
                            Button {
                                UIPasteboard.general.string = model.output
                                copied = true
                            } label: {
                                Label(copied ? t("Скопировано", "Copied") : t("Копировать", "Copy"), systemImage: "doc.on.doc")
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                }
                .padding()
            }
            .navigationTitle("Lapulya Translator")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showSettings = true } label: {
                        Image(systemName: "gearshape")
                    }
                    .accessibilityLabel(t("Настройки", "Settings"))
                    .accessibilityIdentifier("settingsButton")
                    .disabled(model.isBusy)
                }
            }
            .sheet(isPresented: $showSettings) {
                SettingsView(model: model, interfaceEnglish: $interfaceEnglish)
            }
        }
        .translationTask(configuration) { session in
            guard let request = offlineRequest, model.isBusy else { return }
            do {
                let result = try await AppleTranslationAdapter().translate(request, using: session) {
                    model.showLanguageDownload()
                }
                model.finish(result)
            } catch {
                model.fail(error, offline: true)
            }
            offlineRequest = nil
        }
    }

    private var controls: some View {
        VStack(spacing: 12) {
            Picker(t("Режим", "Mode"), selection: $model.mode) {
                Text(t("Офлайн", "Offline")).tag(TranslationMode.offline)
                Text(t("ИИ онлайн", "AI online")).tag(TranslationMode.online)
            }
            .pickerStyle(.segmented)

            Picker(t("С языка", "From"), selection: $model.sourceLanguage) {
                Text(t("Авто", "Auto")).tag(String?.none)
                ForEach(TranslationLanguage.available) {
                    Text(languageName($0)).tag(Optional($0.id))
                }
            }

            Picker(t("На язык", "To"), selection: $model.targetLanguage) {
                ForEach(TranslationLanguage.available) {
                    Text(languageName($0)).tag($0.id)
                }
            }
        }
        .padding(12)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
    }

    private func translate() {
        guard let request = model.begin() else { return }
        copied = false
        if model.mode == .online {
            Task { await model.translateOnline(request) }
        } else {
            offlineRequest = request
            if var current = configuration {
                let next = AppleTranslationAdapter.configuration(for: request)
                current.source = next.source
                current.target = next.target
                current.invalidate()
                configuration = current
            } else {
                configuration = AppleTranslationAdapter.configuration(for: request)
            }
        }
    }

    private func errorMessage(_ error: TranslationError) -> String {
        switch error {
        case .emptyInput: t("Введите текст.", "Enter some text.")
        case .sameLanguage: t("Выберите разные языки.", "Choose different languages.")
        case .unsupportedLanguage: t("Эта пара языков не поддерживается. Попробуйте другую.", "This language pair isn't supported. Try another.")
        case .missingAPIKey: t("Добавьте ключ OpenRouter в настройках.", "Add an OpenRouter API key in Settings.")
        case .paidModelNotAllowed: t("Разрешены только бесплатные модели OpenRouter.", "Only free OpenRouter models are allowed.")
        case .unauthorized: t("OpenRouter отклонил API-ключ. Проверьте его.", "OpenRouter rejected the API key. Check it in Settings.")
        case .rateLimited: RateLimitDetails(origin: .unknown, retryAfterSeconds: nil, retryNotAdvised: false).message(english: interfaceEnglish)
        case .rateLimitedDetail(let details): details.message(english: interfaceEnglish)
        case .missingOutput: t("Перевод не получен. Попробуйте ещё раз.", "No translation was returned. Try again.")
        case .offlineUnavailable: t("Офлайн-перевод недоступен. Проверьте загрузку языков или выберите другой язык.", "Offline translation unavailable. Check language downloads or choose another language.")
        case .networkUnavailable: t("Не удалось соединиться с OpenRouter.", "Couldn't connect to OpenRouter.")
        case .serviceError(let code): t("Ошибка OpenRouter (\(code)). Попробуйте позже или выберите другую бесплатную модель.", "OpenRouter error (\(code)). Try later or choose another free model.")
        case .secureStorageUnavailable: t("Хранилище ключей недоступно.", "Secure key storage unavailable.")
        }
    }
}

@MainActor
private struct SettingsView: View {
    @ObservedObject var model: TranslationViewModel
    @Binding var interfaceEnglish: Bool
    @Environment(\.dismiss) private var dismiss
    @State private var apiKey = ""
    @State private var freeModel = OnlineTranslationClient.defaultFreeModel
    @State private var errorText: String?

    private func t(_ ru: String, _ en: String) -> String {
        interfaceEnglish ? en : ru
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(t("Интерфейс", "Interface")) {
                    Toggle("English / Английский", isOn: $interfaceEnglish)
                }
                Section("OpenRouter") {
                    Text(model.hasAPIKey ? t("Ключ сохранён в Keychain.", "Key saved in Keychain.") : t("API-ключ не добавлен.", "No API key saved."))
                    SecureField(t("Новый API-ключ", "New API key"), text: $apiKey)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField(t("Бесплатная модель", "Free model"), text: $freeModel)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Text(t("openrouter/free автоматически выбирает бесплатный резерв. Указанная модель :free не заменяется; платные варианты запрещены.", "openrouter/free can automatically use free alternatives. A selected :free model is not replaced; paid options are blocked."))
                        .font(.footnote)
                    if model.hasAPIKey {
                        Button(t("Удалить API-ключ", "Delete API key"), role: .destructive) {
                            do {
                                try model.deleteAPIKey()
                                errorText = nil
                            } catch {
                                errorText = t("Не удалось удалить ключ.", "Couldn't delete the key.")
                            }
                        }
                    }
                }
                if let errorText {
                    Text(errorText).foregroundStyle(.red)
                }
            }
            .navigationTitle(t("Настройки", "Settings"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(t("Закрыть", "Close")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(t("Сохранить", "Save")) {
                        do {
                            try model.saveSettings(apiKey: apiKey, freeModel: freeModel)
                            apiKey = ""
                            dismiss()
                        } catch TranslationError.paidModelNotAllowed {
                            errorText = t("Укажите бесплатную модель.", "Enter a free model ID.")
                        } catch {
                            errorText = t("Не удалось сохранить настройки.", "Couldn't save settings.")
                        }
                    }
                }
            }
            .onAppear { freeModel = model.model }
        }
    }
}
