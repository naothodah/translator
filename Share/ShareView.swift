import SwiftUI
import Translation
import UIKit

@MainActor
struct ShareView: View {
    let items: [NSExtensionItem]
    let onFinish: () -> Void
    let onCancel: () -> Void

    @StateObject private var model = ShareViewModel()
    @State private var interfaceEnglish = false
    @State private var configuration: TranslationSession.Configuration?
    @State private var offlineRequest: TranslationRequest?
    @State private var onlineTask: Task<Void, Never>?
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
                    Button("RU / EN") { interfaceEnglish.toggle() }
                        .buttonStyle(.bordered)
                        .accessibilityLabel(t("Сменить язык интерфейса", "Change interface language"))

                    if model.isLoading {
                        ProgressView(t("Подготовка текста…", "Preparing text…"))
                    }
                    if let error = model.inputError {
                        Text(inputErrorText(error))
                            .foregroundStyle(.secondary)
                    }

                    Text(t("Предпросмотр", "Preview"))
                        .font(.headline)
                    TextEditor(text: $model.text)
                        .frame(minHeight: 140)
                        .padding(6)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                        .disabled(model.isBusy)

                    Button {
                        UIPasteboard.general.string = model.text
                        copied = true
                    } label: {
                        Label(t("Копировать исходный текст", "Copy source text"), systemImage: "doc.on.doc")
                    }
                    .buttonStyle(.bordered)
                    .disabled(model.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || model.isLoading)

                    controls
                        .disabled(model.isBusy)
                    if model.mode == .online {
                        onlineSettings
                            .disabled(model.isBusy)
                    } else {
                        Text(t(
                            "Apple переводит текст на устройстве. Может потребоваться загрузка языков. Если расширение не поддерживает перевод, скопируйте текст и откройте Lapulya Translator вручную.",
                            "Apple translates text on-device. Language downloads may be required. If translation is unavailable in the extension, copy the text and open Lapulya Translator manually."
                        ))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    }

                    Button(action: translate) {
                        HStack {
                            if model.isTranslating { ProgressView() }
                            Text(t("Перевести", "Translate"))
                                .fontWeight(.semibold)
                                .frame(maxWidth: .infinity)
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(model.isBusy || model.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    if model.needsLanguageDownload {
                        Text(t("Следуйте запросу Apple для загрузки языков.", "Follow Apple's language download prompt."))
                            .font(.footnote)
                    }
                    if let error = model.translationError {
                        Text(translationErrorText(error))
                            .foregroundStyle(.red)
                    }
                    if !model.output.isEmpty {
                        Text(t("Перевод", "Translation")).font(.headline)
                        Text(model.output)
                            .textSelection(.enabled)
                        Button {
                            UIPasteboard.general.string = model.output
                            copied = true
                        } label: {
                            Label(t("Копировать перевод", "Copy translation"), systemImage: "doc.on.doc")
                        }
                        .buttonStyle(.bordered)
                    }
                    if copied {
                        Text(t("Скопировано в буфер обмена.", "Copied to clipboard."))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding()
            }
            .navigationTitle(t("Перевести", "Translate"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(t("Отмена", "Cancel")) { close(cancelled: true) }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(t("Готово", "Done")) { close(cancelled: false) }
                }
            }
        }
        .task {
            await model.load(items)
        }
        .translationTask(configuration) { session in
            guard let request = offlineRequest, model.isTranslating else { return }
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
        VStack(spacing: 10) {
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

    private var onlineSettings: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(t(
                "Текст уйдёт в OpenRouter только после нажатия «Перевести». Ключ основного приложения не доступен здесь автоматически.",
                "Text is sent to OpenRouter only when you tap Translate. The host app's API key is not automatically available here."
            ))
            .font(.footnote)
            .foregroundStyle(.secondary)
            SecureField(t("API-ключ расширения", "Extension API key"), text: $model.sessionAPIKey)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .textFieldStyle(.roundedBorder)
            Toggle(t("Запомнить ключ в Keychain расширения", "Remember key in extension Keychain"), isOn: $model.rememberKey)
            TextField(t("Бесплатная модель", "Free model"), text: $model.freeModel)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .textFieldStyle(.roundedBorder)
            Text(t("openrouter/free выбирает бесплатный резерв; выбранная :free модель фиксирована.", "openrouter/free can use free alternatives; a chosen :free model is fixed."))
                .font(.footnote)
                .foregroundStyle(.secondary)
            if model.hasSavedAPIKey {
                Button(t("Удалить сохранённый ключ", "Delete saved key"), role: .destructive) {
                    model.removeSavedKey()
                }
            }
            if model.keychainWarning {
                Text(t(
                    "Keychain расширения недоступен. Можно ввести ключ только для текущего сеанса.",
                    "Extension Keychain is unavailable. You can enter a key for this session only."
                ))
                .font(.footnote)
                .foregroundStyle(.secondary)
            }
        }
    }

    private func translate() {
        guard let request = model.beginTranslation() else { return }
        copied = false
        if model.mode == .online {
            onlineTask = Task { await model.translateOnline(request) }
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

    private func close(cancelled: Bool) {
        onlineTask?.cancel()
        offlineRequest = nil
        configuration = nil
        model.cancel()
        if cancelled { onCancel() } else { onFinish() }
    }

    private func inputErrorText(_ error: ShareInputError) -> String {
        switch error {
        case .unsupportedAttachment:
            t("Поделитесь текстом или одним изображением. Можно также ввести текст вручную.", "Share text or one image. You can also enter text manually.")
        case .unreadableAttachment:
            t("Вложение не удалось прочитать. Попробуйте другое изображение или введите текст.", "Couldn't read the attachment. Try another image or enter text.")
        case .emptyText:
            t("Переданный текст пуст. Введите текст вручную.", "The shared text is empty. Enter text manually.")
        case .emptyOCR:
            t("На изображении нет читаемого текста. Введите его вручную.", "No readable text in this image. Enter text manually.")
        }
    }

    private func translationErrorText(_ error: TranslationError) -> String {
        switch error {
        case .emptyInput: t("Введите текст.", "Enter text.")
        case .sameLanguage: t("Выберите разные языки.", "Choose different languages.")
        case .unsupportedLanguage: t("Пара языков не поддерживается. Выберите другую.", "This language pair isn't supported. Choose another.")
        case .missingAPIKey: t("Введите ключ OpenRouter или используйте основное приложение.", "Enter an OpenRouter key or use the host app.")
        case .paidModelNotAllowed: t("Допустимы только бесплатные модели.", "Only free models are allowed.")
        case .unauthorized: t("OpenRouter отклонил API-ключ.", "OpenRouter rejected the API key.")
        case .rateLimited: RateLimitDetails(origin: .unknown, retryAfterSeconds: nil, retryNotAdvised: false).message(english: interfaceEnglish)
        case .rateLimitedDetail(let details): details.message(english: interfaceEnglish)
        case .missingOutput: t("Перевод не получен.", "No translation was returned.")
        case .offlineUnavailable:
            t("Офлайн-перевод недоступен здесь. Скопируйте текст и откройте основное приложение или явно выберите онлайн.", "Offline translation is unavailable here. Copy the text into the host app, or explicitly select online.")
        case .networkUnavailable: t("Не удалось соединиться с OpenRouter.", "Couldn't connect to OpenRouter.")
        case .serviceError(let code): t("Ошибка OpenRouter (\(code)).", "OpenRouter error (\(code)).")
        case .secureStorageUnavailable: t("Keychain недоступен. Введите ключ на текущий сеанс.", "Keychain unavailable. Enter a key for this session.")
        }
    }
}
