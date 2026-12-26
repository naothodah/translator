import Foundation
import XCTest
@testable import LapulyaTranslator

final class KeyboardInputTests: XCTestCase {
    @MainActor
    func testOrdinaryTypingGoesDirectlyToHostWithoutBufferOrNetwork() {
        KeyboardNetworkProbe.reset()
        let model = Self.model()
        var inserted: [String] = []
        model.typeKey("a") { inserted.append($0) }
        model.typeKey(" ") { inserted.append($0) }
        XCTAssertEqual(inserted, ["a", " "])
        XCTAssertTrue(model.buffer.isEmpty)
        XCTAssertEqual(KeyboardNetworkProbe.count, 0)
    }

    @MainActor
    func testDirectDeleteCallsHostExactlyOnce() {
        let model = Self.model()
        var count = 0
        model.deleteKey { count += 1 }
        XCTAssertEqual(count, 1)
        XCTAssertTrue(model.buffer.isEmpty)
    }

    @MainActor
    func testComposeBufferHandlesSpaceAndGraphemeDeleteWithoutTouchingHost() {
        let model = Self.model()
        model.setEntryMode(.compose)
        var hostInsertions = 0
        var hostDeletions = 0
        model.typeKey("П") { _ in hostInsertions += 1 }
        model.typeKey(" ") { _ in hostInsertions += 1 }
        model.typeKey("👩‍💻") { _ in hostInsertions += 1 }
        model.deleteKey { hostDeletions += 1 }
        XCTAssertEqual(model.buffer, "П ")
        XCTAssertEqual(hostInsertions, 0)
        XCTAssertEqual(hostDeletions, 0)
    }

    @MainActor
    func testOfflineCompletionDoesNotInsertUntilRequested() throws {
        KeyboardNetworkProbe.reset()
        let model = Self.model()
        model.setEntryMode(.compose)
        var inserted: [String] = []
        model.typeKey("Привет") { inserted.append($0) }
        _ = try XCTUnwrap(model.beginTranslation())
        model.receiveTranslation(TranslationResult(text: "Hello"))
        XCTAssertTrue(inserted.isEmpty)
        XCTAssertEqual(model.translatedText, "Hello")
        XCTAssertEqual(KeyboardNetworkProbe.count, 0)
        model.insertTranslation { inserted.append($0) }
        XCTAssertEqual(inserted, ["Hello"])
        XCTAssertTrue(model.buffer.isEmpty)
        XCTAssertTrue(model.translatedText.isEmpty)
    }

    @MainActor
    func testEditingComposeBufferInvalidatesPreviousTranslation() throws {
        let model = Self.model()
        model.setEntryMode(.compose)
        model.typeKey("Hello") { _ in XCTFail("No host write / Нет записи в приложение") }
        _ = try XCTUnwrap(model.beginTranslation())
        model.receiveTranslation(TranslationResult(text: "Привет"))
        model.typeKey("!") { _ in XCTFail("No host write / Нет записи в приложение") }
        model.insertTranslation { _ in XCTFail("Stale translation must not insert / Нельзя вставлять устаревший перевод") }
        XCTAssertTrue(model.translatedText.isEmpty)
        XCTAssertEqual(model.buffer, "Hello!")
    }

    @MainActor
    func testInsertOriginalIsAnExplicitFallback() {
        let model = Self.model()
        model.setEntryMode(.compose)
        model.typeKey("Hello") { _ in XCTFail("No host write / Нет записи в приложение") }
        var result: String?
        model.insertOriginal { result = $0 }
        XCTAssertEqual(result, "Hello")
        XCTAssertTrue(model.buffer.isEmpty)
    }

    @MainActor
    func testOnlineWithoutFullAccessCannotStartOrSend() {
        KeyboardNetworkProbe.reset()
        let model = Self.model()
        model.setEntryMode(.compose)
        model.typeKey("Hello") { _ in }
        model.translationMode = .online
        model.onlineConsent = true
        model.acceptPastedKey("test-key")
        XCTAssertFalse(model.hasSessionKey)
        XCTAssertNil(model.beginTranslation())
        XCTAssertEqual(model.failure, .fullAccessRequired)
        XCTAssertEqual(KeyboardNetworkProbe.count, 0)
    }

    @MainActor
    func testOnlineWithFullAccessButNoConsentCannotStart() {
        KeyboardNetworkProbe.reset()
        let model = Self.model()
        model.updateFullAccess(true)
        model.setEntryMode(.compose)
        model.typeKey("Hello") { _ in }
        model.translationMode = .online
        model.acceptPastedKey("test-key")
        XCTAssertNil(model.beginTranslation())
        XCTAssertEqual(model.failure, .consentRequired)
        XCTAssertEqual(KeyboardNetworkProbe.count, 0)
    }

    @MainActor
    func testExplicitOnlineRequestRequiresAccessAndConsentAndDoesNotAutoInsert() async throws {
        KeyboardNetworkProbe.reset()
        let model = Self.model()
        model.updateFullAccess(true)
        model.setEntryMode(.compose)
        model.typeKey("Hello") { _ in }
        model.targetLanguage = "ru"
        model.translationMode = .online
        model.onlineConsent = true
        model.acceptPastedKey("test-key")
        XCTAssertEqual(KeyboardNetworkProbe.count, 0)
        let request = try XCTUnwrap(model.beginTranslation())
        await model.translateOnline(request)
        XCTAssertEqual(KeyboardNetworkProbe.count, 1)
        XCTAssertEqual(model.translatedText, "Привет")
        XCTAssertFalse(model.hasSessionKey)
        XCTAssertFalse(model.onlineConsent)
        var inserted: String?
        model.insertTranslation { inserted = $0 }
        XCTAssertEqual(inserted, "Привет")
    }

    @MainActor
    func testRevokingFullAccessBeforeRequestClearsConsentAndSessionKey() async throws {
        KeyboardNetworkProbe.reset()
        let model = Self.model()
        model.updateFullAccess(true)
        model.setEntryMode(.compose)
        model.typeKey("Hello") { _ in }
        model.translationMode = .online
        model.onlineConsent = true
        model.acceptPastedKey("test-key")
        let request = try XCTUnwrap(model.beginTranslation())
        model.updateFullAccess(false)
        await model.translateOnline(request)
        XCTAssertEqual(KeyboardNetworkProbe.count, 0)
        XCTAssertFalse(model.onlineConsent)
        XCTAssertFalse(model.hasSessionKey)
    }

    @MainActor
    func testOfflineFailureNeverStartsNetwork() throws {
        KeyboardNetworkProbe.reset()
        let model = Self.model()
        model.setEntryMode(.compose)
        model.typeKey("Hello") { _ in }
        _ = try XCTUnwrap(model.beginTranslation())
        model.fail(TranslationError.offlineUnavailable, offline: true)
        XCTAssertEqual(model.failure, .translation(.offlineUnavailable))
        XCTAssertEqual(model.buffer, "Hello")
        XCTAssertEqual(KeyboardNetworkProbe.count, 0)
    }

    @MainActor
    func testBufferChangesRequireRenewedOnlineConsent() {
        KeyboardNetworkProbe.reset()
        let model = Self.model()
        model.updateFullAccess(true)
        model.setEntryMode(.compose)
        model.typeKey("Hello") { _ in }
        model.translationMode = .online
        model.onlineConsent = true
        model.typeKey("!") { _ in }
        XCTAssertFalse(model.onlineConsent)
        XCTAssertNil(model.beginTranslation())
        XCTAssertEqual(model.failure, .consentRequired)
        XCTAssertEqual(KeyboardNetworkProbe.count, 0)
    }

    @MainActor
    private static func model() -> KeyboardInputModel {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [KeyboardNetworkProbe.self]
        return KeyboardInputModel(
            onlineClient: OnlineTranslationClient(session: URLSession(configuration: config)),
            keychain: KeychainStore(service: "com.lapulya.test.keyboard.\(UUID().uuidString)")
        )
    }
}

private final class KeyboardNetworkProbe: URLProtocol {
    private static let lock = NSLock()
    private static var total = 0

    static var count: Int {
        lock.lock()
        defer { lock.unlock() }
        return total
    }

    static func reset() {
        lock.lock()
        total = 0
        lock.unlock()
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        Self.lock.lock()
        Self.total += 1
        Self.lock.unlock()
        let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil,
                                       headerFields: ["Content-Type": "application/json"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(#"{"choices":[{"message":{"content":"Привет"}}]}"#.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
