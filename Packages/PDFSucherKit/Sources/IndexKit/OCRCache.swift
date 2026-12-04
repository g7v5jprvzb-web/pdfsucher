// OCRCache.swift — 1.5.2: finished recognitions by file content, kept outside the index
import CoreGraphics
import Foundation

/// Finished text recognitions (text and word boxes) by content hash and page, in one file outside the index folder
/// (`defaultURL`). It outlives „Index löschen“ and a new index folder, so a rebuilt index takes over every page recognized
/// before instead of running Vision again (M2 Pro, 20.11.: recognition was 87 % of a 17-minute rebuild).
/// Keys are "<SHA-256 hex>|<page index>" like `IndexStore.recognizedPages`; `engine` (the recognition setup) is part of
/// every stored key, so another setup never takes over old results. Best effort: a failed read finds nothing, a failed
/// write is dropped — the index itself never depends on this file.
public final class OCRCache: Sendable {
    /// `~/Library/Application Support/PDFSucher/OCR-Cache.sqlite` (next to, not inside, `Indexes-v6`).
    public static var defaultURL: URL {
        URL.applicationSupportDirectory
            .appendingPathComponent("PDFSucher", isDirectory: true)
            .appendingPathComponent("OCR-Cache.sqlite", isDirectory: false)
    }

    public let fileURL: URL
    private let engine: String
    private let db: SQLiteConnection

    public init(fileURL: URL, engine: String) throws {
        self.fileURL = fileURL
        self.engine = engine
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        db = try SQLiteConnection(path: fileURL.path)
        try db.execute("CREATE TABLE IF NOT EXISTS ocr(key TEXT PRIMARY KEY, hash TEXT NOT NULL, text TEXT NOT NULL, words TEXT NOT NULL)")
        try db.execute("CREATE INDEX IF NOT EXISTS ocr_hash ON ocr(hash)")
    }

    /// The stored results for these keys ("<hash>|<page>"); keys without one are left out.
    public func results(for keys: Set<String>) -> [String: OCRResult] {
        var found: [String: OCRResult] = [:]
        for key in keys {
            guard let row = try? db.query("SELECT text, words FROM ocr WHERE key = ?", [.text("\(engine)|\(key)")]).first,
                  case .text(let text)? = row["text"], case .text(let words)? = row["words"],
                  let decoded = Self.decode(words) else { continue }
            found[key] = OCRResult(text: text, words: decoded)
        }
        return found
    }

    /// Stores one result under its key ("<hash>|<page>"), replacing an older one.
    public func store(_ result: OCRResult, key: String) {
        guard let hash = key.split(separator: "|").first else { return }
        _ = try? db.run("INSERT OR REPLACE INTO ocr(key, hash, text, words) VALUES (?, ?, ?, ?)",
                        [.text("\(engine)|\(key)"), .text(String(hash)), .text(result.text), .text(Self.encode(result.words))])
    }

    /// Forgets every result of these contents („Texterkennung neu ausführen“ must run Vision again).
    public func remove(hashes: Set<String>) {
        guard !hashes.isEmpty else { return }
        _ = try? db.transaction {
            for hash in hashes { _ = try db.run("DELETE FROM ocr WHERE hash = ?", [.text(hash)]) }
        }
    }

    /// Bytes on disk, with the `-wal` and `-shm` files (settings „Speicher“).
    public var byteCount: Int {
        [fileURL.path, fileURL.path + "-wal", fileURL.path + "-shm"].reduce(0) { sum, path in
            sum + (((try? FileManager.default.attributesOfItem(atPath: path))?[.size] as? Int) ?? 0)
        }
    }

    /// Forgets everything and gives the space back (settings „Speicher“ → „Leeren“). The indexes keep their text.
    public func removeAll() throws {
        try db.execute("DELETE FROM ocr")
        try db.execute("VACUUM")
        try db.execute("PRAGMA wal_checkpoint(TRUNCATE)")
    }

    // Words as "location,length,x,y,w,h" separated by ";" (doubles round-trip exactly through `description`).
    static func encode(_ words: [OCRWord]) -> String {
        words.map { w in
            [Double(w.range.location), Double(w.range.length), w.box.minX, w.box.minY, w.box.width, w.box.height]
                .map { "\($0)" }.joined(separator: ",")
        }.joined(separator: ";")
    }

    static func decode(_ string: String) -> [OCRWord]? {
        guard !string.isEmpty else { return [] }
        var words: [OCRWord] = []
        for item in string.split(separator: ";") {
            let v = item.split(separator: ",").compactMap { Double($0) }
            guard v.count == 6 else { return nil }
            words.append(OCRWord(range: NSRange(location: Int(v[0]), length: Int(v[1])),
                                 box: CGRect(x: v[2], y: v[3], width: v[4], height: v[5])))
        }
        return words
    }
}
