# Device IPA / IPA для iPhone

## Русский

**Цель:** собрать IPA для физического iPhone 13 (iOS 18+) без платного аккаунта разработчика, без встроенной подписи или профиля. IPA версии 0.1.1 создаётся только после успешных тестов симулятора и ядра. Идентификаторы приложения и обоих расширений остаются неизменными.

**Подход:** GitHub Actions на macOS 15 с Xcode 16.4 и XcodeGen, Release для `generic/platform=iOS`, ARM64. Сборка для симулятора не подходит для телефона, а автоматическая подпись CI потребовала бы секретов Apple. Поэтому CI только собирает и проверяет пакет. Подпись выполняется на компьютере пользователя. Публикация в App Store не предусмотрена.

### Получение файла

1. Откройте [Actions](https://github.com/naothodah/translator/actions), выберите успешный запуск **iOS build and tests / Сборка и тесты iOS** на ветке `lapulya/ios-router-reliability`.
2. В разделе **Artifacts** скачайте **LapulyaTranslator-0.1.1-unsigned-iphoneos-arm64** (потребуется вход в GitHub; хранение 14 дней).
3. Распакуйте скачанный ZIP. Внутри находится `LapulyaTranslator-unsigned.ipa` и контрольная сумма SHA-256. В PowerShell можно сравнить обе суммы:
   ```powershell
   Get-FileHash .\LapulyaTranslator-unsigned.ipa -Algorithm SHA256
   Get-Content .\SHA256SUMS.txt
   ```
4. Не распаковывайте сам IPA. Это ещё неподписанный пакет, который нельзя установить напрямую.

### Подпись на Windows

- Используйте [официальный Sideloadly](https://sideloadly.io/) с вашим Apple ID и iPhone по USB; по инструкции Sideloadly необходимы настольные версии iTunes и iCloud (не версии Microsoft Store).
- Сохраните оба расширения: **Share** и **Keyboard**. Не выбирайте их удаление. Подписывающая программа должна корректно создать взаимосвязанные идентификаторы для приложения и двух расширений.
- Бесплатная [учётная запись Apple Personal Team](https://developer.apple.com/help/account/basics/about-your-developer-account/) ограничена тремя приложениями на устройство, десятью App IDs и семидневными профилями; необходимо обновлять подпись через семь дней. Возможности конкретного инструмента и подпись расширений нужно проверить на устройстве.
- После установки и включения режима разработчика проверьте запуск, клавиатуру в «Настройки → Основные → Клавиатура → Клавиатуры», меню «Поделиться», скачивание языков Apple Translation и перевод. Ввод ключа OpenRouter только в приложении/расширении, не в CI.

**Ограничение проверки:** CI проверяет сборку для iPhoneOS, ARM64, наличие обоих расширений, их идентификаторы и целостность ZIP. Пользователь подтвердил установку предыдущей версии 0.1.0 на iPhone 13, запуск, обычный ввод клавиатуры, OCR через «Поделиться» и офлайн-перевод в основном приложении. Для обновления 0.1.1 нужна повторная локальная подпись с сохранением прежних идентификаторов. Онлайн API и перевод внутри расширений пока не подтверждены. Секреты и учётная запись Apple не передаются GitHub.

## English

**Goal:** Build an IPA for a physical iPhone 13 (iOS 18+) without paid developer membership, embedded signing, or provisioning. Version 0.1.1 is packaged only after successful simulator and core tests. Host and both extension bundle identifiers remain unchanged.

**Approach:** GitHub Actions on macOS 15, Xcode 16.4 and XcodeGen; Release for `generic/platform=iOS`, ARM64. The simulator binary cannot be installed on a phone; CI signing would require Apple credentials. CI builds and verifies the unsigned bundle only. Signing happens on the user's own computer. No App Store release.

### Get the file

1. Open [Actions](https://github.com/naothodah/translator/actions) and select the successful **iOS build and tests / Сборка и тесты iOS** run on `lapulya/ios-router-reliability`.
2. Under **Artifacts**, download **LapulyaTranslator-0.1.1-unsigned-iphoneos-arm64** (GitHub login required, retained for 14 days).
3. Extract the downloaded ZIP, containing `LapulyaTranslator-unsigned.ipa` and a SHA-256 checksum. In PowerShell, compare the two values:
   ```powershell
   Get-FileHash .\LapulyaTranslator-unsigned.ipa -Algorithm SHA256
   Get-Content .\SHA256SUMS.txt
   ```
4. Do not unpack the IPA itself. This is unsigned and cannot be installed directly.

### Windows signing

- Use [official Sideloadly](https://sideloadly.io/) with your own Apple ID and iPhone over USB; Sideloadly requires the desktop versions of iTunes and iCloud, not Microsoft Store versions.
- Keep both **Share** and **Keyboard** extensions; do not choose removal. The signer needs to provision mutually compatible identifiers for the host and both extensions.
- Free [Apple Personal Team](https://developer.apple.com/help/account/basics/about-your-developer-account/) provisioning is limited to three apps per device, ten App IDs and seven-day provisioning profiles; refresh signing every seven days. The signer's capability and extension provisioning require verification on the device.
- After installation and enabling Developer Mode, test the app, keyboard in Settings → General → Keyboard → Keyboards, Share menu, Apple Translation language download, and actual translation. Enter OpenRouter credentials only in the app/extension, not CI.

**Verification boundary:** CI verifies the iPhoneOS ARM64 build, both extensions, their identifiers and ZIP integrity. The user confirmed installation, launch, ordinary keyboard typing, OCR via Share and host offline translation on an iPhone 13 for version 0.1.0. Version 0.1.1 requires local signing with the same identifiers. Live online API and translation within the extensions remain unverified. No Apple account or secrets are sent to GitHub.
