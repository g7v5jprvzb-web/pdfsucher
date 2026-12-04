import CoreGraphics
import Foundation
import IndexKit
@testable import OfficeKit
import Testing
import TestSupport

/// 1.5.2: a PowerPoint deck is searchable after phase 1, one provisional page per visible slide; the layout replaces them.
@Suite("PowerPoint sofort durchsuchbar")
struct PowerPointPreviewTextTests {
    struct TwoSlides: PageLayoutSource {
        func layout(of url: URL, kind: DocumentKind) async throws -> LayoutResult {
            LayoutResult(pages: [LaidOutPage(text: "Gesetzte Folie eins", words: [], size: CGSize(width: 10, height: 10)),
                                 LaidOutPage(text: "Gesetzte Folie zwei Angebot", words: [], size: CGSize(width: 10, height: 10))],
                         renderer: "fake", layoutVersion: 1)
        }
        func renderer(for kind: DocumentKind) -> (name: String, version: Int) { ("fake", 1) }
    }

    @Test func textPerVisibleSlide() throws {
        let dir = try PDFFixtures.tempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = try OfficeFixtures.pptx(slides: ["Titel", "Versteckt", "Das Angebot\nfür Kunden"], hidden: [1], in: dir)
        let pages = try #require(PowerPointPreviewText.pages(of: url))
        #expect(pages.count == 2, "hidden slide left out, like the layout")
        #expect(pages[0].contains("Titel"))
        #expect(pages[1].contains("Angebot") && pages[1].contains("Kunden"))
        #expect(PowerPointPreviewText.pages(of: dir.appendingPathComponent("fehlt.pptx")) == nil)
        try Data("kein zip".utf8).write(to: dir.appendingPathComponent("kaputt.pptx"))
        #expect(PowerPointPreviewText.pages(of: dir.appendingPathComponent("kaputt.pptx")) == nil)
        #expect(PowerPointPreviewText.pages(of: try OfficeFixtures.pptx(slides: ["", ""], name: "leer.pptx", in: dir)) == nil)
    }

    @Test func searchableOnTheRightSlideAfterPhaseOneAndReplacedByTheLayout() async throws {
        let base = try PDFFixtures.tempDirectory().resolvingSymlinksInPath()
        defer { try? FileManager.default.removeItem(at: base) }
        let root = base.appendingPathComponent("docs", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try OfficeFixtures.pptx(slides: ["Titel", "Das Angebot gilt bald"], name: "deck.pptx", in: root)
        let store = try IndexStore(fileURL: base.appendingPathComponent("index.sqlite"), root: root)
        let indexer = Indexer(root: root, store: store, layout: TwoSlides(), layoutDuringUpdate: false,
                              officePreview: { PowerPointPreviewText.pages(of: $0) })
        let report = try await indexer.update { _ in }
        #expect(report.added == 1 && report.noText.isEmpty && report.failed.isEmpty)
        let doc = try #require(try store.documents().first { $0.relativePath == "deck.pptx" })
        #expect(doc.status == .ok && doc.pageCount == 0, "page count unknown until the layout")
        #expect(try store.match("Angebot", in: .words).map(\.pageIndex) == [1], "found on its slide")
        #expect(try store.pendingLayoutJobs().map(\.relativePath) == ["deck.pptx"])

        _ = try await indexer.layOutPending { _ in }
        #expect(try store.pendingLayoutJobs().isEmpty)
        #expect(try store.match("bald", in: .words).isEmpty, "the provisional text is gone")
        #expect(try store.match("Gesetzte", in: .words).map(\.pageIndex).sorted() == [0, 1])
    }
}
