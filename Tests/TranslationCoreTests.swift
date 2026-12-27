import Foundation
import XCTest
@testable import LapulyaTranslator

final class TranslationCoreTests: XCTestCase {
    private let request = TranslationRequest(text: "Hello", sourceLanguage: "en", targetLanguage: "ru")
    private let freeModel = "google/gemma-4-31b-it:free"

    override func tearDown() {
        StubURLProtocol.handler = nil
        StubURLProtocol.responseHeaders = [:]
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
            Self.assertZeroPrice(json)
            return (200, #"{"choices":[{"message":{"content":"Привет"}}]}"#)
        }
        let result = try await client().translate(request, apiKey: "test-key", model: freeModel)
        XCTAssertEqual(result, TranslationResult(text: "Привет"))
    }

    func testAutomaticFreeRouterUsesFreeOnlyFailover() async throws {
        StubURLProtocol.handler = { urlRequest in
            let data = try XCTUnwrap(Self.requestBody(urlRequest))
            let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
            XCTAssertEqual(json["model"] as? String, "openrouter/free")
            XCTAssertNil(json["models"], "Do not supply paid or hidden fallback model IDs")
            XCTAssertEqual((json["provider"] as? [String: Any])?["allow_fallbacks"] as? Bool, true)
            Self.assertZeroPrice(json)
            return (200, #"{"choices":[{"message":{"content":"Привет"}}]}"#)
        }
        let result = try await client().translate(request, apiKey: "test-key", model: "openrouter/free")
        XCTAssertEqual(result, TranslationResult(text: "Привет"))
    }

    private static func assertZeroPrice(_ json: [String: Any], file: StaticString = #filePath, line: UInt = #line) {
        let prices = (json["provider"] as? [String: Any])?["max_price"] as? [String: Int]
        XCTAssertEqual(prices, ["prompt": 0, "completion": 0, "request": 0, "image": 0], file: file, line: line)
        XCTAssertNil(json["plugins"], file: file, line: line)
    }

    func testProvider429IsNotReportedAsAnUnknownQuota() async {
        StubURLProtocol.responseHeaders = ["x-openrouter-error-origin": "provider", "Retry-After": "45"]
        await assertDistinctRateLimit(status: 429, body: #"{"error":{"code":429,"message":"DO_NOT_EXPOSE_RAW_BODY"}}"#, origin: .provider, waitRange: 45...45)
    }

    func testAccount429WithDailyResetIsDistinct() async {
        StubURLProtocol.responseHeaders = ["X-RateLimit-Reset": String(Int((Date().timeIntervalSince1970 + 300) * 1000))]
        await assertDistinctRateLimit(status: 429, body: #"{"error":{"code":429,"metadata":{"limit_source":"openrouter_free_tier_daily"}}}"#, origin: .openRouter, waitRange: 295...300)
    }

    func testEmbeddedProvider429InHTTP200IsNotMissingOutput() async {
        await assertDistinctRateLimit(status: 200, body: #"{"error":{"code":429,"metadata":{"limit_source":"upstream_provider_shared_pool"}}}"#, origin: .provider)
    }


    func testInvalidTimingAndUnknownOriginStayGeneric() async {
        StubURLProtocol.responseHeaders = ["x-openrouter-error-origin": "DO_NOT_EXPOSE_RAW_BODY",
                                           "Retry-After": "NaN", "X-RateLimit-Reset": "999999999999999999999"]
        await assertHTTPError(429, expected: .rateLimited)
    }

    func testConflictingOriginsDoNotMakeAccountOrProviderClaim() async {
        StubURLProtocol.responseHeaders = ["x-openrouter-error-origin": "provider", "Retry-After": "20"]
        await assertDistinctRateLimit(status: 429, body: #"{"error":{"code":429,"metadata":{"limit_source":"openrouter_free_tier_daily"}}}"#,
                                      origin: .unknown, waitRange: 20...20)
    }

    func testMetadataTimingFallbackWhenResponseHeaderIsAbsent() async {
        await assertDistinctRateLimit(status: 429,
                                      body: #"{"error":{"code":429,"metadata":{"limit_source":"openrouter_free_tier_per_minute","headers":{"Retry-After":"30"}}}}"#,
                                      origin: .openRouter, waitRange: 30...30)
    }

    func testShouldNotRetrySameRequest() async {
        StubURLProtocol.responseHeaders = ["X-Should-Retry": "false", "Retry-After": "12"]
        await assertDistinctRateLimit(status: 429, body: #"{"error":{"code":429,"metadata":{"limit_source":"openrouter_guardrail_rate_limit"}}}"#,
                                      origin: .openRouter, retryNotAdvised: true)
    }

    private func assertDistinctRateLimit(
        status: Int,
        body: String,
        origin: RateLimitDetails.Origin,
        waitRange: ClosedRange<Int>? = nil,
        retryNotAdvised: Bool = false
    ) async {
        var requests = 0
        StubURLProtocol.handler = { _ in
            requests += 1
            return (status, body)
        }
        do {
            _ = try await client().translate(request, apiKey: "test-key", model: freeModel)
            XCTFail("Expected typed rate limit error")
        } catch {
            guard let translatedError = error as? TranslationError,
                  case .rateLimitedDetail(let details) = translatedError else {
                XCTFail("Expected typed diagnostic; got \(error)")
                return
            }
            XCTAssertEqual(details.origin, origin)
            XCTAssertEqual(details.retryNotAdvised, retryNotAdvised)
            if let waitRange {
                guard let seconds = details.retryAfterSeconds else {
                    XCTFail("Expected retry hint")
                    return
                }
                XCTAssertTrue(waitRange.contains(seconds))
            } else {
                XCTAssertNil(details.retryAfterSeconds)
            }
            for english in [false, true] {
                XCTAssertTrue(details.message(english: english).contains("429"))
                XCTAssertFalse(details.message(english: english).contains("DO_NOT_EXPOSE_RAW_BODY"))
                XCTAssertFalse(details.message(english: english).contains("test-key"))
            }
        }
        XCTAssertEqual(requests, 1, "The client must not retry automatically")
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
    static var responseHeaders: [String: String] = [:]
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        do {
            let handler = try XCTUnwrap(Self.handler)
            let (status, body) = try handler(request)
            let url = try XCTUnwrap(request.url)
            let response = try XCTUnwrap(HTTPURLResponse(
                url: url, statusCode: status, httpVersion: nil,
                headerFields: ["Content-Type": "application/json"].merging(Self.responseHeaders) { _, value in value }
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
