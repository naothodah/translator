import Foundation
import XCTest
@testable import LapulyaTranslator

final class TranslationCoreTests: XCTestCase {
    private let request = TranslationRequest(text: "Hello", sourceLanguage: "en", targetLanguage: "ru")
    private let freeModel = "google/gemma-4-31b-it:free"

    override func tearDown() {
        StubURLProtocol.handler = nil
        super.tearDown()
    }

    private func client() -> OnlineTranslationClient {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubURLProtocol.self]
        return OnlineTranslationClient(session: URLSession(configuration: config))
    }

    func testBlankInputRejectedBeforeNetwork() async {
        StubURLProtocol.handler = { _ in
            XCTFail("No network call expected for empty input")
            return (500, "{}")
        }
        let blank = TranslationRequest(text: " \n ", sourceLanguage: nil, targetLanguage: "ru")
        do {
            _ = try await client().translate(blank, apiKey: "test-key", model: freeModel)
            XCTFail("Expected blank input error")
        } catch {
            XCTAssertEqual(error as? TranslationError, .emptyInput)
        }
    }

    func testPaidModelRejectedBeforeNetwork() async {
        StubURLProtocol.handler = { _ in
            XCTFail("Paid model must never cause a request")
            return (500, "{}")
        }
        do {
            _ = try await client().translate(request, apiKey: "test-key", model: "openai/gpt-4o")
            XCTFail("Expected free-only validation")
        } catch {
            XCTAssertEqual(error as? TranslationError, .paidModelNotAllowed)
        }
    }

    func testMissingKeyRejectedBeforeNetwork() async {
        StubURLProtocol.handler = { _ in
            XCTFail("No request expected without a key")
            return (500, "{}")
        }
        do {
            _ = try await client().translate(request, apiKey: " ", model: freeModel)
            XCTFail("Expected missing key error")
        } catch {
            XCTAssertEqual(error as? TranslationError, .missingAPIKey)
        }
    }

    func testOnlyExplicitFreeModelIDsAreAccepted() {
        XCTAssertTrue(OnlineTranslationClient.isFreeModel("openrouter/free"))
        XCTAssertTrue(OnlineTranslationClient.isFreeModel(freeModel))
        XCTAssertFalse(OnlineTranslationClient.isFreeModel("openai/gpt-4o:free,openai/gpt-4o"))
        XCTAssertFalse(OnlineTranslationClient.isFreeModel("openai/gpt-4o"))
    }

    func testSuccessParsesTranslationAndSendsOnlyOneFreeModel() async throws {
        StubURLProtocol.handler = { urlRequest in
            XCTAssertEqual(urlRequest.url?.absoluteString, "https://openrouter.ai/api/v1/chat/completions")
            XCTAssertEqual(urlRequest.httpMethod, "POST")
            XCTAssertEqual(urlRequest.value(forHTTPHeaderField: "Authorization"), "Bearer test-key")
            let data = try XCTUnwrap(Self.requestBody(urlRequest))
            let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
            XCTAssertEqual(json["model"] as? String, "google/gemma-4-31b-it:free")
            XCTAssertNil(json["models"], "Do not send a fallback model array")
            XCTAssertEqual((json["provider"] as? [String: Any])?["allow_fallbacks"] as? Bool, false)
            return (200, #"{"choices":[{"message":{"content":"Привет"}}]}"#)
        }
        let result = try await client().translate(request, apiKey: "test-key", model: freeModel)
        XCTAssertEqual(result, TranslationResult(text: "Привет"))
    }

    func testUnauthorizedMapsToCredentialError() async {
        await assertHTTPError(401, expected: .unauthorized)
    }

    func testRateLimitMapsToDistinctError() async {
        await assertHTTPError(429, expected: .rateLimited)
    }

    func testMissingTranslationReturnsError() async {
        StubURLProtocol.handler = { _ in (200, #"{"choices":[]}"#) }
        do {
            _ = try await client().translate(request, apiKey: "test-key", model: freeModel)
            XCTFail("Expected missing output error")
        } catch {
            XCTAssertEqual(error as? TranslationError, .missingOutput)
        }
    }

    private func assertHTTPError(_ status: Int, expected: TranslationError) async {
        StubURLProtocol.handler = { _ in (status, "{}") }
        do {
            _ = try await client().translate(request, apiKey: "test-key", model: freeModel)
            XCTFail("Expected HTTP error")
        } catch {
            XCTAssertEqual(error as? TranslationError, expected)
        }
    }

    private static func requestBody(_ request: URLRequest) -> Data? {
        if let data = request.httpBody { return data }
        guard let stream = request.httpBodyStream else { return nil }
        stream.open()
        defer { stream.close() }
        var result = Data()
        let capacity = 4096
        var buffer = [UInt8](repeating: 0, count: capacity)
        while true {
            let count = stream.read(&buffer, maxLength: capacity)
            if count <= 0 { return count == 0 ? result : nil }
            result.append(contentsOf: buffer.prefix(count))
        }
    }
}

private final class StubURLProtocol: URLProtocol {
    static var handler: ((URLRequest) throws -> (Int, String))?
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        do {
            let handler = try XCTUnwrap(Self.handler)
            let (status, body) = try handler(request)
            let url = try XCTUnwrap(request.url)
            let response = try XCTUnwrap(HTTPURLResponse(
                url: url, statusCode: status, httpVersion: nil,
                headerFields: ["Content-Type": "application/json"]
            ))
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data(body.utf8))
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}
