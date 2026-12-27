# Клавиатура / Keyboard Extension

## По-русски

После установки подписанного приложения откройте **Настройки → Основные → Клавиатура → Клавиатуры → Новая клавиатура** и выберите Lapulya. Переключайтесь системной кнопкой глобуса (на некоторых устройствах iOS показывает её сама). Клавиатура имеет русскую/английскую раскладки, регистр, числа, знаки, пробел, перевод строки и удаление.

- **Ввод:** буквы и команды вводятся прямо в открытое приложение. Клавиатура не читает текст до или после курсора и не записывает обычный ввод в буфер перевода.
- **Перевод:** переключитесь в отдельный буфер, напечатайте текст, выберите режим/язык, нажмите «Перевести», затем отдельно «Вставить перевод». Можно явно вставить исходный текст. Изменив буфер или язык после перевода, нельзя случайно вставить устаревший результат.
- **Офлайн:** попытка Apple Translation в расширении, если доступна. При недоступности вставьте исходный текст и вручную используйте основное приложение; скрытого перехода на интернет нет.
- **ИИ онлайн:** только если вы вручную включили полный доступ в настройках iOS, явно разрешили отправить текущий буфер и нажали «Перевести». Ключ OpenRouter вводится исключительно явным нажатием «Вставить API-ключ из буфера» после того, как вы сами его скопировали. Ключ не показывается, буфер обмена автоматически не читается. По желанию ключ можно сохранить в отдельном Keychain клавиатуры; при недоступности Keychain ключ используется только для сеанса. Очистите буфер обмена после копирования ключа. Ключ основного приложения не читается, App Group и общая группа Keychain не предполагаются. Используется только бесплатный `openrouter/free` с автоматическим бесплатным резервом.
- При закрытии клавиатуры сбрасываются набранный внутренний буфер, сеансовый ключ и согласие на отправку. Обычный ввод не требует полного доступа.

**Ограничения iOS:** некоторые приложения могут запретить сторонние клавиатуры. В защищённых полях (например, паролях) и полях номера телефона iOS показывает системную клавиатуру. Нельзя переводить произвольный текст вокруг курсора; необходимо напечатать его в отдельном буфере или использовать Share. В версии 0.1.0 пользователь подтвердил появление клавиатуры и обычный ввод в «Заметках» на iPhone 13. Сетевой режим, перевод внутри расширения и его Keychain требуют отдельной проверки.

## English

After installing the signed app, open **Settings → General → Keyboard → Keyboards → Add New Keyboard** and choose Lapulya. Switch via the system globe (on some devices iOS supplies it). Russian/English layouts, shift, numbers, punctuation, space, return and delete are available.

- **Type:** input goes directly to the host app. The keyboard never reads text before or after the cursor and does not record ordinary input in the translation buffer.
- **Compose:** explicitly enter the separate buffer, type, select mode/language, tap Translate and then separately Insert translation. Insert original is an explicit fallback. Editing the buffer or languages invalidates stale results.
- **Offline:** attempts Apple Translation in the extension when supported. If unavailable, insert the original and open the host manually; never silently switches online.
- **AI online:** only when full access is enabled manually in iOS Settings, the user explicitly consents to send the current buffer, and taps Translate. Paste the OpenRouter API key using the explicit Paste API key from clipboard button after copying it yourself. The key is never displayed and the clipboard is never read automatically. Optionally store the key in the separate keyboard Keychain; if unavailable, use a session-only key. Clear the clipboard after copying a key. The host key is not read and App Groups/shared Keychain are not assumed. Only the free `openrouter/free` router with automatic free alternatives is used.
- Closing the keyboard resets the internal compose buffer, session key and sending consent. Normal typing does not need full access.

**iOS limitations:** some apps may disallow third-party keyboards. iOS presents the system keyboard for secure/password and phone-number fields. Arbitrary host text around the cursor is not translated; type into the compose buffer or use Share. The user confirmed keyboard switching and normal typing in Notes on a signed iPhone 13 with version 0.1.0. Online mode, translation inside the extension and its Keychain remain to be verified.
