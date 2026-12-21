import SwiftUI
import FolioCore

enum DrawingMode: Equatable {
    case ink, select, shape(PageShape), text, laser
}

/// One undo history per open drawing. Page arrays share storage until an edit.
@MainActor final class DrawingSession: ObservableObject {
    private let save: ([InkPage]) -> Void
    let history = UndoManager()
    @Published private(set) var pages: [InkPage]
    @Published private(set) var index = 0
    var page: InkPage { pages[index] }
    @Published private(set) var mode = DrawingMode.ink
    @Published var selection = DrawingSelection()
    @Published var correction: (id: UUID, stroke: InkStroke)?
    @Published private(set) var draft: PageObject?
    @Published var textSize: CGFloat = 28
    @Published var textBold = false
    @Published var textColor = 0x24282E
    private var lastMode = DrawingMode.ink
    weak var canvas: InkView?
    // Retain only the most recent PDF page to reuse its document for the next slide.
    var activeBackdrop: PDFBackdrop?
    var selected: PageObject? {
        guard selection.count == 1, let id = selection.objectIDs.first else { return nil }
        return page.objects.first { $0.id == id }
    }

    init(pages: [InkPage], save: @escaping ([InkPage]) -> Void) {
        self.pages = pages.isEmpty ? [InkPage()] : pages
        self.save = save
        history.levelsOfUndo = 80
    }

    func go(_ step: Int) {
        guard pages.indices.contains(index + step) else { return }
        canvas?.finishText()
        selection = DrawingSelection()
        correction = nil
        index += step
    }

    func edit(_ change: (inout InkPage) -> Void) {
        var next = pages
        change(&next[index])
        guard next[index] != page else { return }
        replace(next, at: index)
    }

    func choose(_ mode: DrawingMode) {
        canvas?.finishText()
        selection = DrawingSelection()
        correction = nil
        if mode == .laser && self.mode != .laser { lastMode = self.mode }
        self.mode = mode
        canvas?.takeFocus()
    }

    func toggleLaser() { choose(mode == .laser ? lastMode : .laser) }

    func commit(_ stroke: InkStroke, autoShape: Bool) {
        if autoShape, let match = ShapeRecognition.recognize(stroke, pageSize: page.canvasSize) {
            let item = match.makeObject(for: stroke)
            edit { $0.objects.append(item) }
            correction = (item.id, stroke)
        } else {
            edit { $0.strokes.append(stroke) }
        }
    }

    func keepSketch() {
        guard let correction, page.objects.contains(where: { $0.id == correction.id }) else { return }
        edit {
            $0.objects.removeAll { $0.id == correction.id }
            $0.strokes.append(correction.stroke)
        }
    }

    func insert(_ object: PageObject) {
        canvas?.finishText()
        edit { $0.objects.append(object) }
        mode = .select
        selection = DrawingSelection(objectIDs: [object.id])
        canvas?.takeFocus()
    }

    func insert(_ content: PageObject.Content, size: CGSize, at point: CGPoint? = nil) {
        let center = point ?? canvas?.visibleCenter ?? CGPoint(x: page.canvasSize.width / 2, y: page.canvasSize.height / 2)
        var item = PageObject(content, frame: CGRect(origin: .zero, size: size))
        item.move(to: CGPoint(x: center.x - size.width / 2, y: center.y - size.height / 2), pageSize: page.canvasSize)
        insert(item)
    }

    func insertImage(_ image: NSImage, at point: CGPoint? = nil) {
        guard let data = FolioImage.encoded(image) else { NSSound.beep(); return }
        let factor = min(1, 440 / image.size.width, 460 / image.size.height)
        insert(.image(data), size: CGSize(width: image.size.width * factor,
                                         height: image.size.height * factor), at: point)
    }

    func changeSelection(_ update: (inout PageObject) -> Void) {
        guard let id = selected?.id, let i = page.objects.firstIndex(where: { $0.id == id }) else { return }
        edit { update(&$0.objects[i]) }
    }

    func moveSelection(by offset: CGPoint) {
        let current = selection
        guard !current.isEmpty, offset != .zero else { return }
        var moved = current
        edit { moved = current.move(by: offset, in: &$0) }
        selection = moved
    }

    func duplicateSelection() {
        let current = selection
        guard !current.isEmpty else { return }
        var copies = DrawingSelection()
        edit { copies = current.duplicate(in: &$0) }
        selection = copies
        canvas?.takeFocus()
    }

    func deleteSelection() {
        let current = selection
        guard !current.isEmpty else { return }
        edit { current.delete(in: &$0) }
        selection = DrawingSelection()
    }

    func arrange(front: Bool) {
        let ids = selection.objectIDs
        guard !ids.isEmpty else { return }
        edit {
            let items = $0.objects.filter { ids.contains($0.id) }
            $0.objects.removeAll { ids.contains($0.id) }
            $0.objects.insert(contentsOf: items, at: front ? $0.objects.count : 0)
        }
    }

    func beginText(_ object: PageObject) {
        selection = DrawingSelection()
        mode = .text
        textSize = object.fontSize ?? 28
        textBold = object.bold ?? false
        textColor = object.color
        draft = object
    }

    // Autosave each text edit through the normal debounced writer. Keep the original
    // page intact in memory until commit so the entire edit undoes in a single step.
    private func applyingText(_ item: PageObject) -> [InkPage] {
        var updated = pages
        let empty = item.text?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty != false
        if let i = page.objects.firstIndex(where: { $0.id == item.id }) {
            if empty { updated[index].objects.remove(at: i) }
            else { updated[index].objects[i] = item }
        } else if !empty { updated[index].objects.append(item) }
        return updated
    }

    func previewText(_ object: PageObject) {
        guard draft?.id == object.id else { return }
        draft = object
        persist(applyingText(object))
    }

    func endText(_ object: PageObject?) {
        guard let original = draft else { return }
        draft = nil
        if let object {
            let next = applyingText(object)
            if next != pages { replace(next, at: index) }
            else if original != object { persist(next) }
        } else {
            persist(pages)
        }
        mode = .select
        if page.objects.contains(where: { $0.id == original.id }) {
            selection = DrawingSelection(objectIDs: [original.id])
        }
    }

    func updateTextStyle(color: Int? = nil, size: CGFloat? = nil, bold: Bool? = nil) {
        if draft == nil, selected?.text != nil {
            changeSelection { item in
                if let color { item.color = color }
                if let size { item.fontSize = size }
                if let bold { item.bold = bold }
                item = CanvasText.fitted(item, pageSize: page.canvasSize)
            }
            return
        }
        if let color { textColor = color }
        if let size { textSize = size }
        if let bold { textBold = bold }
        canvas?.updateTextStyle(color: textColor, fontSize: textSize, bold: textBold)
    }

    /// Replace only the initial blank placeholder. Existing drawings, including
    /// previously imported PDF pages, remain in order on either side of the import.
    func insertPDF(_ imported: [InkPage]) {
        guard !imported.isEmpty else { return }
        canvas?.finishText()
        let insertAt = isPlaceholder(pages) ? 0 : index + 1
        var next = insertAt == 0 ? [] : pages
        next.insert(contentsOf: imported, at: insertAt)
        replace(next, at: insertAt)
        choose(.ink)
    }

    func addPage() {
        canvas?.finishText()
        replace(pages + [InkPage(paper: page.paper)], at: pages.count)
    }

    func deletePage() {
        canvas?.finishText()
        var next = pages
        next.remove(at: index)
        if next.isEmpty { next.append(InkPage()) }
        replace(next, at: min(index, next.count - 1))
    }

    private func replace(_ next: [InkPage], at position: Int) {
        let previous = pages
        let previousIndex = index
        history.registerUndo(withTarget: self) { session in
            session.replace(previous, at: previousIndex)
        }
        correction = nil
        if next[position].id != page.id || page.strokes != next[position].strokes ||
            history.isUndoing || history.isRedoing {
            selection = DrawingSelection()
        } else {
            selection.objectIDs.formIntersection(next[position].objects.map(\.id))
        }
        if index >= next.count { index = position }
        pages = next
        index = position
        persist(next)
    }

    private func isPlaceholder(_ pages: [InkPage]) -> Bool {
        pages.count == 1 && pages[0].pdf == nil && pages[0].strokes.isEmpty &&
            pages[0].objects.isEmpty && pages[0].paper == .lined
    }

    private func persist(_ next: [InkPage]) {
        save(isPlaceholder(next) ? [] : next)
    }
}
