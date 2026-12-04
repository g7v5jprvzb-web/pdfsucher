import CoreGraphics
import Foundation
@testable import IndexKit
import Testing
import TestSupport
import UniformTypeIdentifiers

/// 1.5.2: recognitions outlive the index: a rebuilt index (deleted, or a new index folder) takes them over from the
/// OCR cache instead of running Vision again.
@Suite("OCR cache")
struct OCRCacheTests {
    struct Env {
        let base: URL, root: URL
        func cleanup() { try? FileManager.default.removeItem(at: base) }
        func url(_ name: String) -> URL { root.appendingPathComponent(name) }
        func store(_ name: String) throws -> IndexStore { try IndexStore(fileURL: base.appendingPathComponent(name), root: root) }
        func cache(engine: String = "test-1") throws -> OCRCache {
            try OCRCache(fileURL: base.appendingPathComponent("cache/OCR-Cache.sqlite"), engine: engine)
        }
    }

    func makeEnv() throws -> Env {
        let base = try PDFFixtures.tempDirectory()
        let root = base.appendingPathComponent("Quelle", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try OCRFixtures.write(try OCRFixtures.textImage(["Rechnung"], size: CGSize(width: 200, height: 100), fontSize: 20).image,
                              to: root.appendingPathComponent("a.png"), type: .png)
        return Env(base: base, root: root)
    }

    @Test func aNewIndexTakesOverFromTheCache() async throws {
        let env = try makeEnv(); defer { env.cleanup() }
        let first = try env.store("alt.sqlite")
        let stub = StubOCR()
        _ = try await Indexer(root: env.root, store: first, ocr: stub, ocrCache: try env.cache()).update { _ in }
        #expect(stub.calls.count == 1)

        let rebuilt = try env.store("neu.sqlite")
        let again = StubOCR()
        let report = try await Indexer(root: env.root, store: rebuilt, ocr: again, ocrCache: try env.cache()).update { _ in }
        #expect(again.calls.isEmpty, "\(again.calls)")
        #expect(report.ocr.recognized == 1)
        let old = try #require(try first.ocrPage(relativePath: "a.png", pageIndex: 0))
        let new = try #require(try rebuilt.ocrPage(relativePath: "a.png", pageIndex: 0))
        #expect(new.text == old.text && new.words == old.words && !new.words.isEmpty)
        #expect(try rebuilt.pendingOCRJobs().isEmpty)
    }

    @Test func anotherEngineRecognizesAgain() async throws {
        let env = try makeEnv(); defer { env.cleanup() }
        _ = try await Indexer(root: env.root, store: try env.store("alt.sqlite"), ocr: StubOCR(), ocrCache: try env.cache()).update { _ in }
        let stub = StubOCR()
        _ = try await Indexer(root: env.root, store: try env.store("neu.sqlite"), ocr: stub,
                              ocrCache: try env.cache(engine: "test-2")).update { _ in }
        #expect(stub.calls.count == 1)
    }

    @Test func forgottenContentIsRecognizedAgain() async throws {
        let env = try makeEnv(); defer { env.cleanup() }
        let first = try env.store("alt.sqlite")
        _ = try await Indexer(root: env.root, store: first, ocr: StubOCR(), ocrCache: try env.cache()).update { _ in }
        let hashes = try first.recognizedContentHashes()
        #expect(hashes.count == 1)
        try env.cache().remove(hashes: hashes)
        let stub = StubOCR()
        _ = try await Indexer(root: env.root, store: try env.store("neu.sqlite"), ocr: stub, ocrCache: try env.cache()).update { _ in }
        #expect(stub.calls.count == 1)
    }

    @Test func clearingForgetsEverythingAndShrinks() async throws {
        let env = try makeEnv(); defer { env.cleanup() }
        let cache = try env.cache()
        _ = try await Indexer(root: env.root, store: try env.store("alt.sqlite"), ocr: StubOCR(), ocrCache: cache).update { _ in }
        let bytes = { // with -wal/-shm, like the settings show it: before the checkpoint the results lie in the -wal file
            ["", "-wal", "-shm"].reduce(0) { sum, suffix in
                sum + (((try? FileManager.default.attributesOfItem(atPath: cache.fileURL.path + suffix))?[.size] as? Int) ?? 0)
            }
        }
        let before = bytes()
        #expect(before > 0)
        try cache.removeAll()
        #expect(bytes() <= before)
        let stub = StubOCR()
        _ = try await Indexer(root: env.root, store: try env.store("neu.sqlite"), ocr: stub, ocrCache: cache).update { _ in }
        #expect(stub.calls.count == 1)
    }

    @Test func wordsRoundTrip() {
        let words = [OCRWord(range: NSRange(location: 0, length: 8), box: CGRect(x: 0.1, y: 0.2, width: 0.30000000000000004, height: 1.0 / 3)),
                     OCRWord(range: NSRange(location: 9, length: 2), box: CGRect(x: 0, y: 0.5, width: 0.25, height: 0.125))]
        #expect(OCRCache.decode(OCRCache.encode(words)) == words)
        #expect(OCRCache.decode("") == [])
        #expect(OCRCache.decode("1,2,3") == nil)
    }
}
