// ComposeTrayView.swift — „PDF zusammenstellen“ (Chris, 4.12.2026, Mockup „Seiten-Ablage“)
import AppKit
import OutputKit
import SwiftUI
import UniformTypeIdentifiers

/// The „Ablage“ under the grid: a handle to change its height, the buttons, and the pages in their order.
/// Pages are dragged in from the tiles and moved inside by dragging; × takes one out.
struct ComposeTrayView: View {
    static let itemSize = CGSize(width: 90, height: 120)
    /// Item width with its side padding: where the left/right half of an item begins (insertion bar).
    static let slotWidth = itemSize.width + 16

    let model: any ViewerModel
    let cache: ThumbnailCache

    var body: some View {
        let tray = model.tray
        let count = tray.items.count
        VStack(spacing: 0) {
            ComposeTrayHandle(tray: tray)
            HStack(spacing: 12) {
                Text(ViewerText.trayTitle).font(.headline)
                Text(ViewerText.trayCount(count)).foregroundStyle(.secondary).monospacedDigit()
                Spacer()
                if model.isPreparingPrint {
                    ProgressView().controlSize(.small)
                    Text(ViewerText.preparingPrint).foregroundStyle(.secondary)
                }
                Button("Leeren") { tray.clear() }
                Button("Drucken …") { model.printTray() }
                    .disabled(model.isPreparingPrint)
                Button("Als PDF sichern …") { model.saveTray() }
                    .buttonStyle(.borderedProminent)
                    .disabled(model.isPreparingPrint)
            }
            .disabled(count == 0)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            ScrollView(.vertical) {
                if count == 0 {
                    Text(ViewerText.trayEmpty)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: max(40, CGFloat(tray.height) - 100))
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: Self.slotWidth, maximum: Self.slotWidth), spacing: 0)],
                              alignment: .leading, spacing: 10) {
                        ForEach(Array(tray.items.enumerated()), id: \.element.id) { index, item in
                            ComposeTrayItemView(item: item, size: Self.itemSize, cache: cache,
                                                barBefore: tray.insertionIndex == index,
                                                barAfter: index == count - 1 && tray.insertionIndex == count,
                                                onRemove: { tray.remove(item.id) })
                                .frame(width: Self.slotWidth)
                                .onDrag { MainActor.assumeIsolated { ComposeTrayDrag.start(tray, item: item.id) } }
                                .onDrop(of: [.plainText], delegate: ComposeTrayDropDelegate(tray: tray, index: index, untick: untick))
                        }
                    }
                    .padding(8)
                }
            }
            .background(Color(nsColor: .textBackgroundColor).opacity(0.6))
            .overlay(RoundedRectangle(cornerRadius: 8)
                .strokeBorder(tray.insertionIndex == nil ? Color.secondary.opacity(0.4) : Color.accentColor,
                              style: StrokeStyle(lineWidth: tray.insertionIndex == nil ? 1 : 2, dash: [6, 4])))
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .onDrop(of: [.plainText], delegate: ComposeTrayDropDelegate(tray: tray, index: nil, untick: untick))
            .padding(.horizontal, 12)
            .padding(.bottom, 10)
        }
        .frame(height: CGFloat(tray.height))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(ViewerText.trayTitle)
        .accessibilityIdentifier("composeTray")
    }

    /// Pages dropped from the grid lose their tick (they are in the Ablage now).
    private func untick(_ pages: [PageRef]) {
        guard !pages.isEmpty else { return }
        model.selection.remove(Set(pages))
    }
}

/// Starts a drag for the tray; the payload is a marker only, the pages stay in `ComposeTray.drag`.
@MainActor enum ComposeTrayDrag {
    static let marker = "PDFSucher-Seiten"

    static func start(_ tray: ComposeTray, pages: [PageRef]) -> NSItemProvider {
        tray.drag = .pages(pages)
        return NSItemProvider(object: marker as NSString)
    }

    static func start(_ tray: ComposeTray, item: Int) -> NSItemProvider {
        tray.drag = .item(item)
        return NSItemProvider(object: marker as NSString)
    }
}

/// Drop target of one tray item (`index`) or of the whole tray (`index` nil: at the end, unless over an item).
@MainActor struct ComposeTrayDropDelegate: DropDelegate {
    let tray: ComposeTray
    let index: Int?
    let untick: ([PageRef]) -> Void

    func validateDrop(info: DropInfo) -> Bool { tray.drag != nil }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        guard let drag = tray.drag else { return nil }
        let at: Int
        if let index {
            at = info.location.x < ComposeTrayView.slotWidth / 2 ? index : index + 1
        } else {
            at = tray.insertionIndex ?? tray.items.count
        }
        if tray.insertionIndex != at { tray.insertionIndex = at }
        if case .pages = drag { return DropProposal(operation: .copy) }
        return DropProposal(operation: .move)
    }

    func dropExited(info: DropInfo) {
        if index == nil { tray.insertionIndex = nil }
    }

    func performDrop(info: DropInfo) -> Bool {
        guard tray.drag != nil else { return false }
        untick(tray.dropCurrent())
        return true
    }
}

/// One page of the Ablage: thumbnail, „<Datei> S. n“, × to take it out, and the insertion bar before or after it.
struct ComposeTrayItemView: View {
    let item: ComposeTray.Item
    let size: CGSize
    let cache: ThumbnailCache
    let barBefore: Bool
    let barAfter: Bool
    let onRemove: () -> Void
    @State private var image: NSImage?

    var body: some View {
        let label = ViewerText.trayLabel(item.page)
        VStack(spacing: 4) {
            ZStack {
                if let image {
                    Image(nsImage: image).resizable().interpolation(.high).aspectRatio(contentMode: .fit)
                } else {
                    ProgressView().controlSize(.small)
                }
            }
            .frame(width: size.width, height: size.height)
            .background(Color.secondary.opacity(0.08))
            .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Color.secondary.opacity(0.35), lineWidth: 1))
            .overlay(alignment: .topTrailing) {
                Button(action: onRemove) {
                    Image(systemName: "xmark.circle.fill").imageScale(.large)
                }
                .buttonStyle(.borderless)
                .help("Aus der Ablage nehmen")
                .accessibilityLabel("\(label) aus der Ablage nehmen")
                .padding(2)
            }
            Text(label)
                .font(.caption)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(width: size.width)
        }
        .padding(.horizontal, 8)
        .overlay(alignment: .leading) { if barBefore { insertionBar } }
        .overlay(alignment: .trailing) { if barAfter { insertionBar } }
        .help(label)
        .task(id: item.page) { image = await cache.thumbnail(for: item.page, size: size) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }

    private var insertionBar: some View {
        Capsule().fill(Color.accentColor).frame(width: 3, height: size.height)
    }
}

/// The line above the Ablage with a grip in the middle: drag to make it taller or lower (remembered).
struct ComposeTrayHandle: View {
    let tray: ComposeTray
    @State private var start: Double?
    @State private var hovering = false

    var body: some View {
        ZStack {
            Rectangle().fill(Color(nsColor: .separatorColor)).frame(height: 1)
            Capsule().fill(Color.secondary.opacity(0.6)).frame(width: 44, height: 5)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 12)
        .contentShape(Rectangle())
        .onHover { inside in
            guard inside != hovering else { return }
            hovering = inside
            if inside { NSCursor.resizeUpDown.push() } else { NSCursor.pop() }
        }
        .onDisappear { if hovering { hovering = false; NSCursor.pop() } }
        // Global: the handle itself moves while the Ablage grows.
        .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .global)
            .onChanged { value in
                let base = start ?? tray.height
                if start == nil { start = base }
                tray.height = base - value.translation.height
            }
            .onEnded { _ in start = nil })
        .help("Ziehen, um die Ablage größer oder kleiner zu machen")
        .accessibilityElement()
        .accessibilityLabel("Höhe der Ablage")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: tray.height += 20
            case .decrement: tray.height -= 20
            @unknown default: break
            }
        }
        .accessibilityIdentifier("composeTrayHandle")
    }
}
