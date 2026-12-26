# Lapulya Translator

Native iOS 18+ translator foundation (SwiftUI, Apple Translation, OpenRouter). Russian and English UI.

## Build
On a Mac with Xcode 16 or newer and XcodeGen:
```sh
brew install xcodegen
xcodegen generate
open LapulyaTranslator.xcodeproj
```
Select an iOS 18+ simulator or a device signed with your Apple account. CI performs an unsigned simulator build and unit tests independently of device provisioning. A real iPhone is required to verify Apple's language downloads and translation.

## Modes
- **Offline:** Apple translates on-device using installed languages. First use may request downloads. Availability varies by language pair and device. Online fallback is never automatic.
- **Online AI:** Add your own OpenRouter key in Settings. It stays in the device Keychain. The request explicitly uses `openrouter/free` or one model ID ending in `:free`; paid models and paid fallback are disallowed. Text is sent to OpenRouter only when Translate is tapped. Free quotas and availability are provider-controlled.
- The host does not persist entered text or results; copying is explicit.

Keyboard, share extension, OCR and Safari integration are separate future modules. They are not included in this foundation. Installation on Windows requires a separate valid signing/provisioning workflow; an unsigned simulator build cannot be installed on an iPhone.
