import Testing
import Foundation
import OutputKit
@testable import ViewerUI

@MainActor @Suite("PDF zusammenstellen (Ablage)")
struct ComposeTrayTests {
    let a = URL(fileURLWithPath: "/docs/A.pdf")
    let b = URL(fileURLWithPath: "/docs/B.pptx")

    func page(_ url: URL, _ i: Int) -> PageRef { PageRef(url: url, pageIndex: i) }
    func fresh() -> ComposeTray { ComposeTray(defaults: UserDefaults(suiteName: "ComposeTray-\(UUID())")!) }

    @Test func startsHiddenEmptyAndDefaultHeight() {
        let tray = fresh()
        #expect(!tray.isVisible)
        #expect(tray.items.isEmpty)
        #expect(tray.height == ComposeTray.defaultHeight)
    }

    @Test func insertKeepsOrderAndAllowsTheSamePageTwice() {
        let tray = fresh()
        tray.insert([page(a, 0), page(a, 2)], at: 0)
        tray.insert([page(b, 4)], at: 1)
        tray.insert([page(a, 0)], at: 99)          // past the end → appended
        #expect(tray.pages == [page(a, 0), page(b, 4), page(a, 2), page(a, 0)])
        #expect(Set(tray.items.map(\.id)).count == 4)
    }

    @Test func moveUsesTheGapBeforeTheMove() {
        let tray = fresh()
        tray.insert([page(a, 0), page(a, 1), page(a, 2), page(a, 3)], at: 0)
        let first = tray.items[0].id
        tray.move(first, to: 3)                     // bar between 3rd and 4th item
        #expect(tray.pages == [page(a, 1), page(a, 2), page(a, 0), page(a, 3)])
        let last = tray.items[3].id
        tray.move(last, to: 0)
        #expect(tray.pages == [page(a, 3), page(a, 1), page(a, 2), page(a, 0)])
        tray.move(tray.items[1].id, to: 4)          // to the end
        #expect(tray.pages == [page(a, 3), page(a, 2), page(a, 0), page(a, 1)])
    }

    @Test func removeAndClear() {
        let tray = fresh()
        tray.insert([page(a, 0), page(a, 1)], at: 0)
        tray.remove(tray.items[0].id)
        #expect(tray.pages == [page(a, 1)])
        tray.clear()
        #expect(tray.items.isEmpty)
    }

    @Test func dropPagesAtTheBarAndReturnThem() {
        let tray = fresh()
        tray.insert([page(a, 0), page(a, 1)], at: 0)
        tray.drag = .pages([page(b, 0), page(b, 1)])
        tray.insertionIndex = 1
        #expect(tray.dropCurrent() == [page(b, 0), page(b, 1)])
        #expect(tray.pages == [page(a, 0), page(b, 0), page(b, 1), page(a, 1)])
        #expect(tray.drag == nil)
        #expect(tray.insertionIndex == nil)
    }

    @Test func dropWithoutBarAppends() {
        let tray = fresh()
        tray.insert([page(a, 0)], at: 0)
        tray.drag = .pages([page(b, 3)])
        tray.dropCurrent()
        #expect(tray.pages == [page(a, 0), page(b, 3)])
    }

    @Test func dropOfAnItemMovesItAndReturnsNoPages() {
        let tray = fresh()
        tray.insert([page(a, 0), page(a, 1), page(a, 2)], at: 0)
        tray.drag = .item(tray.items[2].id)
        tray.insertionIndex = 0
        #expect(tray.dropCurrent().isEmpty)
        #expect(tray.pages == [page(a, 2), page(a, 0), page(a, 1)])
    }

    @Test func dropWithoutDragDoesNothing() {
        let tray = fresh()
        tray.insertionIndex = 0
        #expect(tray.dropCurrent().isEmpty)
        #expect(tray.items.isEmpty)
    }

    @Test func heightIsClampedAndRemembered() {
        let defaults = UserDefaults(suiteName: "ComposeTray-\(UUID())")!
        let tray = ComposeTray(defaults: defaults)
        tray.height = 10_000
        #expect(tray.height == ComposeTray.heightRange.upperBound)
        tray.height = 10
        #expect(tray.height == ComposeTray.heightRange.lowerBound)
        tray.height = 300
        tray.isVisible = true
        let again = ComposeTray(defaults: defaults)
        #expect(again.height == 300)
        #expect(again.isVisible)
        #expect(again.items.isEmpty)               // the pages are not remembered
    }

    @Test func shiftRangeFollowsTheShownPagesInBothDirections() {
        let shown = [0, 2, 5, 7, 9]                 // hit pages only
        #expect(DocumentRow.shiftRange(from: 2, to: 7, shown: shown) == [2, 5, 7])
        #expect(DocumentRow.shiftRange(from: 9, to: 5, shown: shown) == [5, 7, 9])
        #expect(DocumentRow.shiftRange(from: 5, to: 5, shown: shown) == [5])
        #expect(DocumentRow.shiftRange(from: 3, to: 7, shown: shown) == nil)   // anchor not shown
    }

    @Test func dragTakesAllTickedPagesOnlyFromATickedTile() {
        let model = SampleViewerModel()
        model.selection.toggle(page(a, 4))
        model.selection.toggle(page(a, 1))
        #expect(DocumentRow.draggedPages(page(a, 4), model: model) == [page(a, 1), page(a, 4)])
        #expect(DocumentRow.draggedPages(page(a, 7), model: model) == [page(a, 7)])
    }

    @Test func texts() {
        #expect(ViewerText.composeButton(0) == "PDF zusammenstellen")
        #expect(ViewerText.composeButton(12) == "PDF zusammenstellen (12)")
        #expect(ViewerText.trayCount(0) == "leer")
        #expect(ViewerText.trayCount(1) == "1 Seite")
        #expect(ViewerText.trayLabel(page(b, 2)) == "B S. 3")
    }
}
