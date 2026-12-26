# Lapulya Translator iOS MVP Implementation Plan

[Русская версия](2026-12-26-ios-translator.ru.md)

> **For agentic workers:** REQUIRED SUB-SKILL: use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox syntax.

**Goal:** Build a native offline/AI translator with keyboard, system share, and screenshot OCR support.
**Architecture:** XcodeGen multi-target app, pure Swift shared core, platform adapters in app/extension targets. Separate branches and PRs; no edits to `main` directly.
**Tech stack:** Swift, SwiftUI, UIKit, Translation, Vision, URLSession, Keychain, XCTest, XcodeGen, GitHub Actions macOS.
**Spec:** docs/superpowers/specs/2026-12-26-ios-translator-design.md

## Global constraints
iOS 18+, no paid model or external SDK required, no secrets committed, no silent network fallback, no jailbreak/private APIs, no publish/install claims unless verified. App account language: Russian initially; English selectable.

## Review focus
- Empty or whitespace-only input -> reject without network.
- Unavailable offline language or missing model -> clear error, never automatic online fallback.
- Online 401/429 and no output -> show failure, preserve input.
- Share images with no readable text -> show actionable empty state, no automatic network.
- Keyboard with denied full access, secure fields, or unavailable language -> keep ordinary input and explain limit; no reading unrelated app data.

## Task 1 — Foundation + host (Lapulya)
**Files:** project.yml, App/LapulyaTranslatorApp.swift, App/ContentView.swift, App/TranslationViewModel.swift, Core/TranslationTypes.swift, Core/OnlineTranslationClient.swift, Core/KeychainStore.swift, App/AppleTranslationAdapter.swift, Tests/TranslationCoreTests.swift, .github/workflows/ios-ci.yml.

**Interfaces:** `TranslationRequest(text: String, sourceLanguage: String?, targetLanguage: String)`, `TranslationMode` (.offline, .online), `TranslationResult(text: String)`, `TranslationError`; `OnlineTranslationClient.translate(_:apiKey:model:) async throws -> TranslationResult`; offline adapter uses SwiftUI translationTask on supported host views. Network client uses URLSession injection and model validation.

- [ ] Define types and write tests: blank text rejected; paid model rejected; mock 200 parses text; mock 401/429 maps to distinct errors; missing output returns error.
- [ ] Run tests on macOS simulator; confirm failures before implementation.
- [ ] Implement host with text input, language choices, mode and explicit translate/copy. Bind offline availability and language downloads to actionable states. Keychain API key is user-provided; no logging.
- [ ] Configure XcodeGen and GitHub Actions macOS (select available Xcode, run xcodegen generate; use xcodebuild with CODE_SIGNING_ALLOWED=NO and a discovered simulator). Verify compile, all tests and basic host UI.
- [ ] Commit to foundation branch, open draft PR.

## Task 2 — OCR (Grok, independent)
**Files:** OCR/OCRService.swift, OCRTests/OCRServiceTests.swift, OCR/README.md (only these; don't edit project.yml/App/Core/CI).
**Interface:** `struct OCRService { func recognize(_ image: CGImage) async throws -> String }`. Vision text recognition, ordered lines, no network, deterministic empty result.
- [ ] Create tests using known image fixtures generated locally; assert exact recognized short text if stable on simulator, blank image -> empty string and no network.
- [ ] Run tests where available, implement the Vision adapter and cancellation/error handling.
- [ ] Document required permissions, supported languages and what cannot be verified; commit on own branch `grok/ocr` and open draft PR.

## Task 3 — Share extension
**Files:** Share/ShareViewController.swift, Share/Info.plist, Share/ShareView.swift, Tests/ShareInputTests.swift; integrate OCR and Core interfaces in project.yml after merging their branches.
- [ ] Test NSItemProvider text/image selection, unsupported attachment, OCR empty state.
- [ ] Implement explicit preview/translate/copy/done, safe extension activation rules, no automatic network, supported Apple translation adapter if available. If absent, clearly direct to host flow.
- [ ] Build/test extension with unsigned simulator; document manual validation in Messages/Safari/Photos. Commit separately.

## Task 4 — Keyboard extension
**Files:** Keyboard/KeyboardViewController.swift, Keyboard/KeyboardView.swift, Keyboard/Info.plist, Tests/KeyboardInputTests.swift; add this target to project.yml.
- [ ] Test internal input buffer/insert behavior, no silent send, full-access denied.
- [ ] Implement ordinary typing/backspace/space, target selector, explicit Translate then Insert, switch keyboard when the system requests. Online only with intentional full access and secure supported key sharing, no background data access. Offline capability test; if unsupported within extension, document and provide host fallback rather than silently send network requests.
- [ ] Verify on simulator and physical device when signing available. Document limits.
- [ ] Commit separately.

## Task 5 — Integration
- [ ] Merge only reviewed PRs; generate project, run unsigned simulator builds and all tests.
- [ ] Verify no credential in repo or logs; check app, share extension and keyboard target identifiers and signing settings.
- [ ] Document known device validation gap and installation options for Windows users without a Mac. No paid Apple Developer enrollment without user's authorization.
