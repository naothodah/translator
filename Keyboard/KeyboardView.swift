import SwiftUI
import Translation
import UIKit

@MainActor
struct KeyboardView: View {
    @ObservedObject var model: KeyboardInputModel
    let hostInsert: (String) -> Void
    let hostDelete: () -> Void

    @State private var interfaceEnglish = false
    @State private var russianLayout = true
    @State private var uppercase = false
    @State private var numeric = false
    @State private var configuration: TranslationSession.Configuration?
    @State private var offlineRequest: TranslationRequest?
    @State private var onlineTask: Task<Void, Never>?

    private func t(_ ru: String, _ en: String) -> String {
        interfaceEnglish ? en : ru
    }

    private var rows: [[String]] {
        if numeric {
            return ["1234567890", "@#$%&*()-+", "!\"':;?.,/"].map { $0.map(String.init) }
        }
        let letters = russianLayout
            ? ["йцукенгшщзх", "фывапролджэ", "ячсмитьбюёъ"]
            : ["qwertyuiop", "asdfghjkl", "zxcvbnm"]
        return letters.map { row in
            row.map { character in
                uppercase ? String(character).uppercased() : String(character)
            }
        }
    }

    var body: some View {
        VStack(spacing: 5) {
            HStack(spacing: 5) {
                smallButton(model.entryMode == .direct ? t("Ввод ⇄", "Type ⇄") : t("Перевод ⇄", "Compose ⇄")) {
                    model.setEntryMode(model.entryMode == .direct ? .compose : .direct)
                }
                smallButton(russianLayout ? t("Клавиши RU", "Keys RU") : t("Клавиши EN", "Keys EN")) {
                    russianLayout.toggle()
                }
                smallButton(numeric ? "ABC" : "123") { numeric.toggle() }
                smallButton("RU / EN") { interfaceEnglish.toggle() }
                    .accessibilityLabel(t("Сменить язык интерфейса", "Change interface language"))
            }
            .disabled(model.isTranslating)

            if model.entryMode == .compose {
                ScrollView {
                    composePanel
                }
                .frame(maxHeight: 160)
            } else {
                Spacer(minLength: 0)
            }

            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(spacing: 3) {
                    ForEach(Array(row.enumerated()), id: \.offset) { _, key in
                        keyButton(key) {
                            model.typeKey(key, into: hostInsert)
                            if uppercase && !numeric { uppercase = false }
                        }
                    }
                }
            }

            HStack(spacing: 4) {
                keyButton(uppercase ? "⇧" : "⬆︎") { uppercase.toggle() }
                    .accessibilityLabel(t("Регистр", "Shift"))
                keyButton(",") { model.typeKey(",", into: hostInsert) }
                keyButton(t("Пробел", "Space"), weight: 3) {
                    model.typeKey(" ", into: hostInsert)
                }
                keyButton(".") { model.typeKey(".", into: hostInsert) }
                keyButton("↵") { model.typeKey("\n", into: hostInsert) }
                    .accessibilityLabel(t("Новая строка", "Return"))
                keyButton("⌫") { model.deleteKey(hostDelete) }
                    .accessibilityLabel(t("Удалить", "Delete"))
            }
            .disabled(model.isTranslating)
        }
        .padding(5)
        .translationTask(configuration) { session in
            guard let request = offlineRequest, model.isTranslating else { return }
            let generation = model.generation
            do {
                let result = try await AppleTranslationAdapter().translate(request, using: session) {
                    if model.generation == generation { model.showLanguageDownload() }
                }
                try Task.checkCancellation()
                guard model.generation == generation else { return }
                model.receiveTranslation(result)
            } catch {
                guard model.generation == generation else { return }
                model.fail(error, offline: true)
            }
            if model.generation == generation { offlineRequest = nil }
        }
        .onChange(of: model.hasFullAccess) { _, allowed in
            if !allowed { onlineTask?.cancel() }
        }
        .onDisappear {
            onlineTask?.cancel()
            configuration = nil
            offlineRequest = nil
            model.endSession()
        }
    }

    private var composePanel: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(model.buffer.isEmpty ? t("Печатайте здесь для перевода", "Type here to translate") : model.buffer)
                .font(.subheadline)
                .lineLimit(3)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(5)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 6))

            Picker(t("Режим", "Mode"), selection: $model.translationMode) {
                Text(t("Офлайн", "Offline")).tag(TranslationMode.offline)
                Text(t("ИИ онлайн", "AI online")).tag(TranslationMode.online)
            }
            .pickerStyle(.segmented)
            .disabled(model.isTranslating)

            HStack {
                Picker(t("С языка", "From"), selection: $model.sourceLanguage) {
                    Text(t("Авто", "Auto")).tag(String?.none)
                    ForEach(TranslationLanguage.available) {
                        Text(interfaceEnglish ? $0.englishName : $0.russianName).tag(Optional($0.id))
                    }
                }
                Picker(t("На язык", "To"), selection: $model.targetLanguage) {
                    ForEach(TranslationLanguage.available) {
                        Text(interfaceEnglish ? $0.englishName : $0.russianName).tag($0.id)
                    }
                }
            }
            .font(.caption)
            .disabled(model.isTranslating)

            if model.translationMode == .online {
                onlineControls
                    .disabled(model.isTranslating)
            } else {
                Text(t(
                    "Если офлайн недоступен, вставьте исходный текст и откройте Lapulya вручную.",
                    "If offline is unavailable, insert the original and open Lapulya manually."
                ))
                .font(.caption2)
                .foregroundStyle(.secondary)
            }

            HStack {
                Button(action: translate) {
                    if model.isTranslating {
                        ProgressView()
                    } else {
                        Text(t("Перевести", "Translate"))
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(model.isTranslating || model.buffer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Button(t("Вставить текст", "Insert original")) {
                    model.insertOriginal(hostInsert)
                }
                .buttonStyle(.bordered)
                .disabled(model.buffer.isEmpty || model.isTranslating)
                if model.isTranslating {
                    Button(t("Отмена", "Cancel")) {
                        cancelTranslation()
                    }
                    .buttonStyle(.bordered)
                }
            }
            .font(.caption)

            if model.needsLanguageDownload {
                Text(t("Следуйте запросу Apple для загрузки языков.", "Follow Apple's language download prompt."))
                    .font(.caption2)
            }
            if let failure = model.failure {
                Text(failureText(failure)).font(.caption2).foregroundStyle(.red)
            }

            if !model.translatedText.isEmpty {
                Text(model.translatedText)
                    .font(.subheadline)
                    .lineLimit(4)
                Button(t("Вставить перевод", "Insert translation")) {
                    model.insertTranslation(hostInsert)
                }
                .buttonStyle(.borderedProminent)
                .font(.caption)
                .disabled(!model.canInsertTranslation)
            }
        }
        .padding(4)
    }

    private var onlineControls: some View {
        VStack(alignment: .leading, spacing: 5) {
            if !model.hasFullAccess {
                Text(t(
                    "Для сети включите «Полный доступ» в настройках iOS. Обычный ввод работает и без него.",
                    "Enable Allow Full Access in iOS Settings for online mode. Normal typing works without it."
                ))
                .foregroundStyle(.secondary)
                .font(.caption2)
            } else {
                Toggle(t("Разрешаю отправить этот буфер OpenRouter", "I allow sending this buffer to OpenRouter"), isOn: $model.onlineConsent)
                    .font(.caption2)
                Toggle(t("Запомнить ключ в Keychain клавиатуры", "Remember key in keyboard Keychain"), isOn: $model.rememberKey)
                    .font(.caption2)
                Button(t("Вставить API-ключ из буфера", "Paste API key from clipboard")) {
                    // This is the only clipboard read, explicitly requested by the user.
                    // Это единственное чтение буфера обмена, по явному действию пользователя.
                    guard model.hasFullAccess else { return }
                    model.acceptPastedKey(UIPasteboard.general.string)
                }
                .font(.caption)
                .buttonStyle(.bordered)

                if model.hasSessionKey || model.hasSavedAPIKey {
                    Text(t("Ключ доступен. Очистите буфер обмена, если копировали ключ.", "Key available. Clear the clipboard if you copied the key."))
                        .font(.caption2)
                }
                if model.hasSavedAPIKey {
                    Button(t("Удалить ключ", "Delete key"), role: .destructive) {
                        model.removeSavedKey()
                    }
                    .font(.caption)
                }
                if model.keychainWarning {
                    Text(t("Keychain недоступен: ключ можно использовать только в текущем сеансе.", "Keychain unavailable: use a session-only key."))
                        .font(.caption2)
                }
                Text(t("Бесплатная авторотация: openrouter/free. Ключ основного приложения здесь не читается.", "Automatic free routing: openrouter/free. The host app's key is not read here."))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func smallButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption2)
                .lineLimit(1)
                .padding(.horizontal, 4)
                .frame(maxWidth: .infinity, minHeight: 25)
        }
        .buttonStyle(.bordered)
    }

    private func keyButton(_ label: String, weight: Int = 1, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(label.count > 2 ? .caption : .body)
                .frame(maxWidth: .infinity, minHeight: 34)
                .padding(.horizontal, weight == 3 ? 12 : 0)
                .background(.background, in: RoundedRectangle(cornerRadius: 5))
        }
        .buttonStyle(.plain)
        .contentShape(Rectangle())
        .disabled(model.isTranslating)
    }

    private func translate() {
        guard let request = model.beginTranslation() else { return }
        if model.translationMode == .online {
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

    private func cancelTranslation() {
        onlineTask?.cancel()
        offlineRequest = nil
        configuration = nil
        model.cancelTranslation()
    }

    private func failureText(_ failure: KeyboardFailure) -> String {
        switch failure {
        case .fullAccessRequired: t("Для онлайн-перевода нужен полный доступ.", "Online translation requires full access.")
        case .consentRequired: t("Сначала разрешите отправку буфера.", "Allow sending the buffer first.")
        case .emptyClipboardKey: t("В буфере обмена нет ключа.", "No key in the clipboard.")
        case .translation(let error):
            switch error {
            case .emptyInput: t("Введите текст.", "Enter text.")
            case .sameLanguage: t("Выберите разные языки.", "Choose different languages.")
            case .unsupportedLanguage: t("Эта пара не поддерживается.", "Unsupported language pair.")
            case .missingAPIKey: t("Вставьте ключ или откройте основное приложение.", "Paste an API key or open the host app.")
            case .paidModelNotAllowed: t("Только бесплатная модель.", "Only a free model is permitted.")
            case .unauthorized: t("Неверный ключ OpenRouter.", "OpenRouter rejected the key.")
            case .rateLimited: RateLimitDetails(origin: .unknown, retryAfterSeconds: nil, retryNotAdvised: false).message(english: interfaceEnglish)
            case .rateLimitedDetail(let details): details.message(english: interfaceEnglish)
            case .missingOutput: t("Перевод не получен.", "No translation returned.")
            case .offlineUnavailable: t("Офлайн здесь недоступен. Вставьте исходный текст и используйте основное приложение.", "Offline is unavailable here. Insert the original and use the host app.")
            case .networkUnavailable: t("Нет соединения с OpenRouter.", "Couldn't connect to OpenRouter.")
            case .serviceError(let code): t("Ошибка OpenRouter (\(code)).", "OpenRouter error (\(code)).")
            case .secureStorageUnavailable: t("Keychain недоступен. Вставьте ключ на один сеанс.", "Keychain unavailable. Paste a session key.")
            }
        }
    }
}
