# Lapulya Translator — iOS MVP design

[Русская версия](2026-12-26-ios-translator-design.ru.md)

## Goal
Translate text in the host app, messaging apps and other cooperating apps with the fewest possible steps, with offline and AI modes. Target iOS 18+ (including iPhone 13). Development is native Swift/SwiftUI; the public repository contains no credentials.

## Approach
- Native app extensions + shared core (chosen): system keyboard, share/action sheet and host app. This is the broadest integration supported by stock iOS.
- Standalone/web translator: easier to build, but lacks system keyboard and share integration.
- Global overlay: not supported by stock iOS; excluded. No jailbreak or private APIs.

## UX and surfaces
- Host: input, source auto/explicit, Russian/English first plus extensible language list, target, Offline / AI selector, Translate, copy result, settings. No translation until requested.
- Keyboard: ordinary input, target selector, Translate/Insert and an input buffer; never capture unrelated fields or send keystrokes automatically. Works only where third-party keyboards are permitted; secure/phone fields use system keyboard. Online mode requires explicit network consent/full access, and must explain why. If Apple Translation cannot run in an extension, offer an explicit offline handoff to host app rather than claim offline works everywhere.
- Share extension: accept selected text and shared images, OCR using Apple Vision, show recognized text before explicit translation. Copy/use result or finish/cancel. The source app decides whether Share is offered.
- Safari integration and user-initiated Shortcuts can follow the MVP; no arbitrary app UI inspection.
- Apple Translation uses installed language resources (first download may require network). Capability checks expose unsupported/uninstalled languages honestly. Don't silently fall back online.
- Online OpenRouter uses user's own API key stored securely, explicit free model only and no provider fallback to paid models; text is sent only following user action. Do not retain prompts/keys in logs or source. Show service errors and rate limits; online availability is not guaranteed.

## Build and verification
Use XcodeGen project definition, macOS GitHub Actions for unsigned simulator build and unit tests, SwiftUI app and extension targets. No paid dependency. Installation on the user's actual iPhone is separate and requires valid signing/provisioning; test simulator cannot prove extension behavior/device language support. Keep secrets in Keychain; evaluate permitted Keychain sharing and App Groups under the chosen signing path, with safe fallback on restricted signing. No deploy/purchase or publication.
