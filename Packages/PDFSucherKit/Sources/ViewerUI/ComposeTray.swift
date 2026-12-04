// ComposeTray.swift — „PDF zusammenstellen“ (Chris, 4.12.2026, Mockup „Seiten-Ablage“)
import Foundation
import Observation
import OutputKit

/// The „Ablage“ below the grid: pages dragged in, in the user's own order (a page may be in it more than once).
/// Shown and hidden with „PDF zusammenstellen“; its height is set with the handle. Both are remembered, the pages not.
@MainActor @Observable public final class ComposeTray {
    public static let heightRange: ClosedRange<Double> = 120...480
    public static let defaultHeight: Double = 220
    enum Key {
        static let visible = "layout.composeTray.visible"
        static let height = "layout.composeTray.height"
    }

    public struct Item: Identifiable, Hashable, Sendable {
        public let id: Int
        public let page: PageRef
    }

    /// What is being dragged: pages from the grid, or an item of the tray itself.
    enum Drag: Equatable { case pages([PageRef]), item(Int) }

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var nextID = 1
    public private(set) var items: [Item] = []
    /// Set by the grid or the tray when a drag starts; a drop without it (text from another app) is refused.
    @ObservationIgnored var drag: Drag?
    /// Where a drop would land (0…items.count), shown as a bar; nil when nothing is dragged over the tray.
    var insertionIndex: Int?

    public var isVisible: Bool {
        didSet { defaults.set(isVisible, forKey: Key.visible) }
    }

    public var height: Double {
        didSet {
            let clamped = Self.clamp(height)
            if clamped != height { height = clamped; return }
            defaults.set(height, forKey: Key.height)
        }
    }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        isVisible = defaults.bool(forKey: Key.visible)
        height = Self.clamp((defaults.object(forKey: Key.height) as? NSNumber)?.doubleValue ?? Self.defaultHeight)
    }

    public var pages: [PageRef] { items.map(\.page) }

    public func insert(_ pages: [PageRef], at index: Int) {
        let at = min(max(index, 0), items.count)
        let new = pages.map { page in
            defer { nextID += 1 }
            return Item(id: nextID, page: page)
        }
        items.insert(contentsOf: new, at: at)
    }

    /// Moves the item to the gap `index` counted in the list before the move (as the insertion bar shows it).
    public func move(_ id: Int, to index: Int) {
        guard let from = items.firstIndex(where: { $0.id == id }) else { return }
        var at = min(max(index, 0), items.count)
        let item = items.remove(at: from)
        if from < at { at -= 1 }
        items.insert(item, at: at)
    }

    public func remove(_ id: Int) { items.removeAll { $0.id == id } }

    public func clear() { items.removeAll() }

    /// Drops the current drag at `insertionIndex` (else at the end) and ends it. Returns the pages taken from the grid.
    @discardableResult
    func dropCurrent() -> [PageRef] {
        defer { drag = nil; insertionIndex = nil }
        let at = insertionIndex ?? items.count
        switch drag {
        case .pages(let pages):
            insert(pages, at: at)
            return pages
        case .item(let id):
            move(id, to: at)
            return []
        case nil:
            return []
        }
    }

    static func clamp(_ value: Double) -> Double {
        value.isFinite ? min(max(value, heightRange.lowerBound), heightRange.upperBound) : defaultHeight
    }
}
