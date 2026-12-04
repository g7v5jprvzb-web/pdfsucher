// PDFKitTextSource.swift — Task 1.2
import Foundation
import PDFKit
import Synchronization

public enum TextSourceError: Error, Equatable {
    case unreadable(URL)
    case locked(URL)
}

/// Reads the text layer of every page with PDFKit (`PDFPage.string`) and normalizes it with
/// `TextNormalizer`. A file PDFKit cannot open, or one with no pages, is `.unreadable`;
/// a file that needs a password to open is `.locked`. (A PDF with only an owner password
/// opens without one and is read normally.)
/// Each call opens its own `PDFDocument`, so concurrent calls on different files are fine.
/// Throws `CancellationError` between pages when the calling task is cancelled.
///
/// 1.5.2: a long PDF (at least `splitFrom` pages) is read in up to `maxParts` page ranges at once, each with its own
/// `PDFDocument` (one document is not safe across threads), so one big file no longer holds up the end of phase 1 alone
/// (M2 Pro, 20.11.: a 1359-page PDF took 28.9 s and ended phase 1 at 37 s; every other file was done at 21 s).
public struct PDFKitTextSource: TextSource {
    public let splitFrom: Int
    public let maxParts: Int

    public init(splitFrom: Int = 500, maxParts: Int = 4) {
        self.splitFrom = max(2, splitFrom)
        self.maxParts = max(1, maxParts)
    }

    public func pages(of url: URL) throws -> [PageText] {
        try autoreleasepool {
            guard let document = PDFDocument(url: url) else { throw TextSourceError.unreadable(url) }
            if document.isLocked, !document.unlock(withPassword: "") {
                throw TextSourceError.locked(url)
            }
            let count = document.pageCount
            guard count > 0 else { throw TextSourceError.unreadable(url) }
            let parts = count < splitFrom ? 1 : min(maxParts, count / (splitFrom / 2))
            guard parts > 1 else { return try Self.read(document, 0..<count) }
            // Each part opens the file itself. A cancelled run stops the part on the calling thread at once (the
            // others have no task and finish their range, a few seconds at most).
            let size = (count + parts - 1) / parts
            let results = Mutex([[PageText]?](repeating: nil, count: parts))
            DispatchQueue.concurrentPerform(iterations: parts) { part in
                let range = part * size..<min(count, (part + 1) * size)
                let pages: [PageText]? = autoreleasepool {
                    guard let own = PDFDocument(url: url), !own.isLocked || own.unlock(withPassword: ""),
                          own.pageCount == count else { return nil }
                    return try? Self.read(own, range)
                }
                results.withLock { $0[part] = pages }
            }
            if Task.isCancelled { throw CancellationError() }
            let all = results.withLock { $0 }
            guard !all.contains(where: { $0 == nil }) else { throw TextSourceError.unreadable(url) }
            return all.flatMap { $0! }
        }
    }

    private static func read(_ document: PDFDocument, _ range: Range<Int>) throws -> [PageText] {
        var result: [PageText] = []
        result.reserveCapacity(range.count)
        for index in range {
            // Long documents: let a cancelled indexing run stop between pages.
            if Task.isCancelled { throw CancellationError() }
            let text: String = autoreleasepool {
                TextNormalizer.normalize(document.page(at: index)?.string ?? "")
            }
            result.append(PageText(pageIndex: index, text: text))
        }
        return result
    }
}
