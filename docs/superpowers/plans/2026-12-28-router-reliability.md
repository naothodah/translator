# OpenRouter reliability implementation plan / План надёжности OpenRouter

**Goal / Цель:** safe free-only failover and diagnostics / безопасный бесплатный резерв и диагностика.
**Architecture / Архитектура:** shared OnlineTranslationClient and typed localization in Core; three UI entry points share errors. / Общий клиент и типизированные сообщения для трёх точек входа.
**Tech stack / Стек:** Swift, URLSession, XCTest, Xcode 16.4, iOS 18+.
**Spec / Спецификация:** docs/superpowers/specs/2026-12-28-router-reliability-design.md

1. **Red / Красный:** Add payload and 429 tests to Tests/TranslationCoreTests.swift, enable simulator CI on the isolated branch. Baseline should reject assertions for max_price, automatic fallback and differentiated errors. / Проверить, что прежняя реализация не проходит новые тесты.
2. **Green / Зелёный:** Add typed diagnostics in Core/TranslationTypes.swift; encode free guardrails and decode only allowlisted source/wait metadata in Core/OnlineTranslationClient.swift. Share localization with App, Share, Keyboard views. Preserve explicit selection and one network request. / Реализовать минимальные изменения.
3. **Review / Проверка:** Verify unknown/malformed response handling, embedded 429, account-vs-provider classification, retry bounds, no secret leakage, no paid requests. Update bilingual README and historical status. / Проверить границы и обновить описание.
4. **CI / Сборка:** Run full simulator suite. Only when it succeeds, make unsigned ARM64 IPA with both extensions, same bundle IDs and no release. / После успешных тестов собрать IPA без подписи.
