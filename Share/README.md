# Share Extension / Расширение «Поделиться»

## По-русски

1. Установите подписанное приложение на iPhone с iOS 18+.
2. Выберите текст или одно изображение в приложении, поддерживающем «Поделиться».
3. В списке действий выберите Lapulya · Перевести / Translate.
4. Распознанный текст изображения или выделенный исходный текст появляется в редактируемом предпросмотре. Ничего не отправляется автоматически. Можно скопировать исходный текст, выбрать язык и явно нажать «Перевести».
5. Скопируйте результат, нажмите «Готово» или «Отмена».

Офлайн-перевод использует Apple Translation в расширении, если доступен. В случае ошибки можно скопировать текст и вручную открыть Lapulya Translator. Автоматического перехода в онлайн нет. Сам OCR использует Vision и не обращается к онлайн-переводу. Изображения декодируются с пределом 2560 пикселей по длинной стороне; вложения более 24 МиБ отклоняются, чтобы снизить нагрузку на расширение.

Ключ основного приложения не извлекается из расширения. Для явного онлайн-запроса введите свой ключ OpenRouter в защищённом поле, при желании сохраните его в отдельном Keychain расширения. Если Keychain недоступен при выбранном способе подписи, ключ используется только для текущего сеанса и очищается после запроса. Скрытого обмена ключами через App Groups нет. Используются только бесплатные модели: `openrouter/free` допускает автоматический бесплатный резерв, конкретная `:free` модель фиксирована.

В версии 0.1.0 пользователь подтвердил меню «Поделиться» и OCR изображения на iPhone 13. Выбранный текст, перевод непосредственно в расширении и его Keychain требуют отдельной проверки.

## English

1. Install the correctly signed app on an iOS 18+ iPhone.
2. Select text or a single image in an app that supports Share.
3. Choose Lapulya · Перевести / Translate from the share sheet.
4. OCR text or shared text appears in an editable preview. Nothing is sent automatically. Copy the original, select a target language, and explicitly tap Translate.
5. Copy the result and tap Done or Cancel.

Offline translation invokes Apple Translation within the extension if available. If unavailable, copy the text and manually open the host app. It never silently switches to online. OCR uses Vision and does not invoke online translation. Images are decoded to a maximum long edge of 2560 pixels; attachments over 24 MiB are rejected to reduce extension memory pressure.

The host app's API key is not automatically available. For explicit online translation, enter your own OpenRouter key in a secure field; optionally save it to the extension's separate Keychain. If Keychain is unavailable under the selected provisioning method, the key can be used for this session only and is cleared after the request. No hidden App Group key sharing; free-only models. `openrouter/free` allows automatic free alternatives, while a chosen `:free` model is fixed.

The user confirmed the Share sheet and image OCR on a signed iPhone 13 with version 0.1.0. Shared text, translation inside the extension and the extension Keychain require separate verification.
