import CoreGraphics
import Foundation
import UIKit
import XCTest
@testable import LapulyaTranslator

final class OCRServiceTests: XCTestCase {
    private var service: OCRService!

    override func setUp() {
        super.setUp()
        service = OCRService()
        NetworkGuardURLProtocol.reset()
        URLProtocol.registerClass(NetworkGuardURLProtocol.self)
    }

    override func tearDown() {
        URLProtocol.unregisterClass(NetworkGuardURLProtocol.self)
        NetworkGuardURLProtocol.reset()
        service = nil
        super.tearDown()
    }

    func testBlankImageReturnsEmptyStringWithoutNetwork() async throws {
        let image = try Self.makeImage(lines: [])
        let text = try await service.recognize(image)
        XCTAssertEqual(text, "")
        XCTAssertEqual(NetworkGuardURLProtocol.requestCount, 0, "OCR must not open a network connection")
    }

    func testSolidColorImageReturnsEmptyString() async throws {
        let image = try Self.makeImage(lines: [], fill: .black)
        let text = try await service.recognize(image)
        XCTAssertEqual(text, "")
        XCTAssertEqual(NetworkGuardURLProtocol.requestCount, 0)
    }

    func testRecognizesShortLatinTextFromGeneratedFixture() async throws {
        let image = try Self.makeImage(lines: ["HELLO"])
        let text = try await service.recognize(image)
        XCTAssertEqual(
            Self.normalized(text),
            "HELLO",
            "Short high-contrast Latin fixtures should be stable on the iOS Simulator"
        )
        XCTAssertEqual(NetworkGuardURLProtocol.requestCount, 0)
    }

    func testRecognizesShortCyrillicTextFromGeneratedFixture() async throws {
        let image = try Self.makeImage(lines: ["ПРИВЕТ"])
        let text = try await service.recognize(image)
        XCTAssertEqual(
            Self.normalized(text),
            "ПРИВЕТ",
            "Short high-contrast Russian fixtures should be stable when the ru-RU Vision model is available"
        )
        XCTAssertEqual(NetworkGuardURLProtocol.requestCount, 0)
    }

    func testOrdersMultipleLinesTopToBottom() async throws {
        let image = try Self.makeImage(lines: ["FIRST", "SECOND"])
        let text = try await service.recognize(image)
        XCTAssertEqual(Self.normalized(text), "FIRST\nSECOND")
        XCTAssertEqual(NetworkGuardURLProtocol.requestCount, 0)
    }

    func testReadingOrderIsInvariantWhenRowToleranceWouldCreateComparisonCycle() {
        let right = OCRLine(text: "RIGHT", bounds: CGRect(x: 0.6, y: 0.86, width: 0.1, height: 0.04))
        let left = OCRLine(text: "LEFT", bounds: CGRect(x: 0.4, y: 0.85, width: 0.1, height: 0.04))
        let below = OCRLine(text: "BELOW", bounds: CGRect(x: 0.2, y: 0.84, width: 0.1, height: 0.04))
        let expected = "LEFT\nRIGHT\nBELOW"
        let permutations = [
            [right, left, below], [right, below, left],
            [left, right, below], [left, below, right],
            [below, right, left], [below, left, right]
        ]
        for input in permutations {
            XCTAssertEqual(OCRService.joinedText(from: input), expected)
        }
    }

    func testReadingOrderIgnoresWhitespaceOnlyObservations() {
        let blank = OCRLine(text: "  \n ", bounds: CGRect(x: 0.1, y: 0.88, width: 0.1, height: 0.04))
        let text = OCRLine(text: " HELLO ", bounds: CGRect(x: 0.1, y: 0.7, width: 0.1, height: 0.04))
        XCTAssertEqual(OCRService.joinedText(from: [text, blank]), "HELLO")
    }

    func testCancelledTaskThrowsCancellationError() async throws {
        let image = try Self.makeImage(lines: ["HELLO"])
        let task = Task {
            while !Task.isCancelled {
                await Task.yield()
            }
            return try await self.service.recognize(image)
        }
        task.cancel()

        do {
            _ = try await task.value
            XCTFail("Cancelled recognition must throw")
        } catch is CancellationError {
            XCTAssertEqual(NetworkGuardURLProtocol.requestCount, 0)
        }
    }

    /// Renders a high-contrast fixture locally. No bundled image assets and no network.
    private static func makeImage(
        lines: [String],
        fill: UIColor = .white,
        textColor: UIColor = .black
    ) throws -> CGImage {
        let size = CGSize(width: 900, height: max(280, 140 * max(lines.count, 1) + 80))
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let image = renderer.image { context in
            fill.setFill()
            context.fill(CGRect(origin: .zero, size: size))

            let attributes: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 72, weight: .bold),
                .foregroundColor: textColor,
            ]
            for (index, line) in lines.enumerated() {
                let origin = CGPoint(x: 48, y: 48 + CGFloat(index) * 120)
                (line as NSString).draw(at: origin, withAttributes: attributes)
            }
        }
        return try XCTUnwrap(image.cgImage, "Failed to generate a CGImage fixture")
    }

    private static func normalized(_ text: String) -> String {
        text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
    }
}

/// Fails the test suite if OCR attempts any URL loading.
private final class NetworkGuardURLProtocol: URLProtocol {
    private static let lock = NSLock()
    private static var storedCount = 0

    static var requestCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return storedCount
    }

    static func reset() {
        lock.lock()
        storedCount = 0
        lock.unlock()
    }

    override class func canInit(with request: URLRequest) -> Bool {
        lock.lock()
        storedCount += 1
        lock.unlock()
        return true
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
    }

    override func stopLoading() {}
}
