// PowerPointPreviewText.swift — 1.5.2: the text of each visible slide of a .pptx at once, before its layout
import Foundation
import IndexKit
import OOXMLKit

/// The text of every visible slide of a PowerPoint package (`.pptx`, `.pptm`), in presentation order: one entry per
/// visible slide, so entry i is the page SlideKit lays out as page i. Read straight from each slide's XML like
/// `WordPreviewText`: every `a:t`, a line break per paragraph and `a:br`, a space per `a:tab`; master/layout text, notes
/// and charts are left out. Normalized like every stored page (`TextNormalizer`). Phase 1 stores one provisional page per
/// slide so the deck can be searched before the layout phase replaces them with the real pages and word boxes. nil when
/// the package cannot be read or no slide has text (the deck then just waits for its layout, as before).
public enum PowerPointPreviewText {
    public static func pages(of url: URL) -> [String]? {
        guard SupportedSourceTypes.powerpointExtensions.contains(url.pathExtension.lowercased()),
              let slides = try? PresentationSlides.slides(of: url),
              let archive = try? ZipArchive(officePackage: url) else { return nil }
        var pages: [String] = []
        for slide in slides where !slide.hidden {
            let collector = WordPreviewText.Collector()
            if let xml = archive.data(at: slide.partPath) {
                let parser = XMLParser(data: xml)
                parser.delegate = collector
                _ = parser.parse()
            }
            pages.append(TextNormalizer.normalize(collector.text))
        }
        return pages.contains { !$0.isEmpty } ? pages : nil
    }
}
