# Lapulya Translator

**Русский** · [English](#english)

Нативная основа переводчика для iOS 18+ (SwiftUI, Apple Translation, OpenRouter). Интерфейс на русском и английском языках.

## Сборка

На компьютере Mac с Xcode 16 или новее и XcodeGen:

```sh
brew install xcodegen
xcodegen generate
open LapulyaTranslator.xcodeproj
```

Выберите симулятор iOS 18+ или устройство с подписью через свой аккаунт Apple. CI проверяет сборку без подписи и запускает тесты на симуляторе; это не подтверждает возможность установки на устройство. Для проверки загрузки языков и фактического перевода Apple нужен настоящий iPhone.

## Режимы

- **Офлайн:** Apple переводит текст непосредственно на устройстве с установленными языками. При первом запуске система может попросить загрузить языки. Доступность зависит от пары языков и устройства. Переход на онлайн-перевод автоматически не выполняется.
- **ИИ онлайн:** добавьте собственный API-ключ OpenRouter в настройках. Ключ хранится в Keychain устройства. Запрос явно использует `openrouter/free` или один идентификатор модели с суффиксом `:free`; платные модели и платные запасные маршруты запрещены. Текст отправляется OpenRouter только после нажатия «Перевести». Бесплатные лимиты и доступность зависят от провайдера.
- Введённый текст и результат не сохраняются приложением; копирование осуществляется только по вашему действию.

OCR и расширение «Поделиться» подключаются отдельной веткой. В поддерживающем Share приложении выберите текст или одно изображение, затем Lapulya · Перевести / Translate для предпросмотра, явного перевода или копирования. Клавиатура добавляется отдельной веткой: обычный ввод и отдельный буфер перевода, без чтения текста чужих приложений. Для ИИ нужен явно разрешённый полный доступ к клавиатуре. Safari — дальнейший этап. Для установки с Windows необходим отдельный действующий способ подписи и подготовки устройства; неподписанную сборку симулятора нельзя установить на iPhone.

### Документация

- [Архитектура MVP](docs/superpowers/specs/2026-12-26-ios-translator-design.ru.md)
- [План разработки](docs/superpowers/plans/2026-12-26-ios-translator.ru.md)
- [Распознавание текста (OCR)](OCR/README.md)
- [Расширение «Поделиться»](Share/README.md)
- [Клавиатура](Keyboard/README.md)

## English

Native iOS 18+ translator foundation (SwiftUI, Apple Translation, OpenRouter). Russian and English UI.

### Build
On a Mac with Xcode 16 or newer and XcodeGen:
```sh
brew install xcodegen
xcodegen generate
open LapulyaTranslator.xcodeproj
```
Select an iOS 18+ simulator or a device signed with your Apple account. CI performs an unsigned simulator build and unit tests independently of device provisioning. A real iPhone is required to verify Apple's language downloads and translation.

### Modes
- **Offline:** Apple translates on-device using installed languages. First use may request downloads. Availability varies by language pair and device. Online fallback is never automatic.
- **Online AI:** Add your own OpenRouter key in Settings. It stays in the device Keychain. The request explicitly uses `openrouter/free` or one model ID ending in `:free`; paid models and paid fallback are disallowed. Text is sent to OpenRouter only when Translate is tapped. Free quotas and availability are provider-controlled.
- The host does not persist entered text or results; copying is explicit.

The separate Share branch connects OCR and Share Extension. Select text or a single image in an app supporting Share, then Lapulya · Перевести / Translate to preview, request a translation or copy. The separate keyboard branch adds normal typing and a separate translation buffer without reading host text. AI mode requires explicitly granted full access. Safari remains a future stage. Installation on Windows requires a separate valid signing/provisioning workflow; an unsigned simulator build cannot be installed on an iPhone.

### Documentation

- [MVP design](docs/superpowers/specs/2026-12-26-ios-translator-design.md)
- [Implementation plan](docs/superpowers/plans/2026-12-26-ios-translator.md)
- [OCR (Russian)](OCR/README.md)
- [Share extension](Share/README.md)
- [Keyboard extension](Keyboard/README.md)
