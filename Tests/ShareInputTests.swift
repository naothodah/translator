import CoreGraphics
import Foundation
import UIKit
import UniformTypeIdentifiers
import XCTest
@testable import LapulyaTranslator

final class ShareInputTests: XCTestCase {
    @MainActor
    func testLoadsSelectedTextFromItemProvider() async throws {
        let item = NSExtensionItem()
        item.attachments = [NSItemProvider(item: NSString(string: "Hello!"), typeIdentifier: UTType.plainText.identifier)]
        let payload = try await ShareInputLoader().load([item])
        guard case .text(let text) = payload else {
            return XCTFail("Expected shared text / Ожидался переданный текст")
        }
        XCTAssertEqual(text, "Hello!")
    }

    @MainActor
    func testAcceptsAttributedTextWhenNoAttachmentAvailable() async throws {
        let item = NSExtensionItem()
        item.attributedContentText = NSAttributedString(string: "Привет")
        let payload = try await ShareInputLoader().load([item])
        guard case .text(let text) = payload else {
            return XCTFail("Expected attributed shared text / Ожидался переданный текст")
        }
        XCTAssertEqual(text, "Привет")
    }

    @MainActor
    func testLoadsPNGScreenshotAndReturnsOCRPreview() async throws {
        let item = Self.imageItem(try Self.imageData(text: "HELLO"))
        let loader = ShareInputLoader()
        let payload = try await loader.load([item])
        guard case .image = payload else {
            return XCTFail("Expected image / Ожидалось изображение")
        }
        let preview = try await loader.previewText(for: payload)
        XCTAssertEqual(preview, "HELLO")
    }

    @MainActor
    func testBlankImageReturnsActionableEmptyOCR() async throws {
        let item = Self.imageItem(try Self.imageData(text: nil))
        let loader = ShareInputLoader()
        let payload = try await loader.load([item])
        do {
            _ = try await loader.previewText(for: payload)
            XCTFail("Expected empty OCR error / Ожидалась ошибка пустого OCR")
        } catch {
            XCTAssertEqual(error as? ShareInputError, .emptyOCR)
        }
    }

    @MainActor
    func testUnsupportedAttachmentRejected() async {
        let item = NSExtensionItem()
        item.attachments = [NSItemProvider(item: NSData(data: Data("%PDF".utf8)), typeIdentifier: UTType.pdf.identifier)]
        do {
            _ = try await ShareInputLoader().load([item])
            XCTFail("Expected unsupported attachment / Ожидался отказ для вложения")
        } catch {
            XCTAssertEqual(error as? ShareInputError, .unsupportedAttachment)
        }
    }

    @MainActor
    func testWhitespaceTextRejectedInsteadOfTranslating() async {
        let item = NSExtensionItem()
        item.attachments = [NSItemProvider(item: NSString(string: "  \n "), typeIdentifier: UTType.plainText.identifier)]
        do {
            _ = try await ShareInputLoader().load([item])
            XCTFail("Expected empty text error / Ожидалась ошибка пустого текста")
        } catch {
            XCTAssertEqual(error as? ShareInputError, .emptyText)
        }
    }

    @MainActor
    func testPreviewDoesNotStartOnlineTranslation() async {
        ShareNetworkProbe.reset()
        let vm = Self.model()
        let item = NSExtensionItem()
        item.attachments = [NSItemProvider(item: NSString(string: "Hello"), typeIdentifier: UTType.plainText.identifier)]
        await vm.load([item])
        XCTAssertEqual(vm.text, "Hello")
        XCTAssertTrue(vm.output.isEmpty)
        XCTAssertEqual(vm.mode, .offline)
        XCTAssertEqual(ShareNetworkProbe.count, 0)
    }

    @MainActor
    func testOnlineTranslationRequiresExplicitStart() async throws {
        ShareNetworkProbe.reset()
        let vm = Self.model()
        let item = NSExtensionItem()
        item.attachments = [NSItemProvider(item: NSString(string: "Hello"), typeIdentifier: UTType.plainText.identifier)]
        await vm.load([item])
        vm.targetLanguage = "ru"
        vm.mode = .online
        vm.sessionAPIKey = "test-key"
        XCTAssertEqual(ShareNetworkProbe.count, 0)

        let request = try XCTUnwrap(vm.beginTranslation())
        await vm.translateOnline(request)
        XCTAssertEqual(ShareNetworkProbe.count, 1)
        XCTAssertEqual(vm.output, "Привет")
        XCTAssertTrue(vm.sessionAPIKey.isEmpty)
    }

    @MainActor
    func testCancelDiscardsSessionKeyAndStopsNewTranslation() {
        let vm = Self.model()
        vm.text = "Hello"
        vm.sessionAPIKey = "test-key"
        vm.cancel()
        XCTAssertTrue(vm.sessionAPIKey.isEmpty)
        XCTAssertNil(vm.beginTranslation())
    }

    @MainActor
    private static func model() -> ShareViewModel {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [ShareNetworkProbe.self]
        return ShareViewModel(
            onlineClient: OnlineTranslationClient(session: URLSession(configuration: config)),
            keychain: KeychainStore(service: "com.lapulya.test.share.\(UUID().uuidString)")
        )
    }

    private static func imageItem(_ data: Data) -> NSExtensionItem {
        let provider = NSItemProvider()
        provider.registerDataRepresentation(forTypeIdentifier: UTType.png.identifier, visibility: .all) { completion in
            completion(data, nil)
            return nil
        }
        let item = NSExtensionItem()
        item.attachments = [provider]
        return item
    }

    @MainActor
    private static func imageData(text: String?) throws -> Data {
        let size = CGSize(width: 900, height: 280)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            if let text {
                (text as NSString).draw(at: CGPoint(x: 48, y: 48), withAttributes: [
                    .font: UIFont.systemFont(ofSize: 72, weight: .bold),
                    .foregroundColor: UIColor.black
                ])
            }
        }
        return try XCTUnwrap(image.pngData())
    }
}

private final class ShareNetworkProbe: URLProtocol {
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
