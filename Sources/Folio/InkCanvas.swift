import SwiftUI
import FolioCore

struct InkCanvas: NSViewRepresentable {
    @EnvironmentObject private var book: Notebook
    @ObservedObject var session: DrawingSession
    let brush: InkStroke
    let readOnly: Bool
    let autoShape: Bool
    let filled: Bool
    let laserColor: Int
    let laserDuration: TimeInterval

    func makeNSView(context: Context) -> InkView {
        let view = InkView()
        view.setAccessibilityElement(true)
        view.setAccessibilityRole(.group)
        view.setAccessibilityLabel("Drawing paper")
        view.registerForDraggedTypes([.fileURL, .tiff, .png])
        return view
    }

    func updateNSView(_ view: InkView, context: Context) {
        view.book = book
        view.session = session
        session.canvas = view
        view.brush = brush
        view.readOnly = readOnly
        view.autoShape = autoShape
        view.filled = filled
        view.laser.rgb = laserColor
        view.laser.duration = laserDuration
        view.show(session.page, mode: session.mode, selection: session.selection)
    }
}

final class InkView: NSView {
    weak var book: Notebook?
    private var backdrop: PDFBackdrop?
    weak var session: DrawingSession?
    var brush = InkStroke(tool: .pen, color: 0x24282E, width: 3)
    var readOnly = false
    var autoShape = true
    var filled = false
    private var page: InkPage?
    private var paths: [InkPath] = []
    private var live: InkStroke?
    private var flippedStylus = false
    private var mode = DrawingMode.ink
    private var selection = DrawingSelection()
    private let editor = CanvasTextEditor()
    let laser = LaserPointer()
    private var tracking: NSTrackingArea?
    private var marquee: CGRect?
    private var movePreview: (page: InkPage, selection: DrawingSelection, paths: [InkPath], offset: CGPoint)?
    private let renderer = PageRenderer()
    private var drag: Drag?
    private var preview: PageObject?

    private enum Drag {
        case create(PageShape, CGPoint)
        case move(DrawingSelection, CGPoint)
        case marquee(CGPoint, DrawingSelection)
        case resize(PageObject, Int)
    }

    private var pageSize: CGSize { page?.canvasSize ?? InkPage.size }
    private var scale: CGFloat { max(bounds.width, 1) / pageSize.width }
    var visibleCenter: CGPoint {
        CGPoint(x: visibleRect.midX / scale, y: visibleRect.midY / scale)
    }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { !readOnly }
    override var undoManager: UndoManager? { readOnly ? nil : session?.history }
    override var mouseDownCanMoveWindow: Bool { false }

    func takeFocus() {
        if !readOnly { window?.makeFirstResponder(self) }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil {
            DispatchQueue.main.async { [weak self] in self?.takeFocus() }
        }
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        editor.updateScale(scale)
    }

    override func resetCursorRects() {
        let cursor: NSCursor
        switch mode {
        case .select: cursor = .arrow
        case .text: cursor = .iBeam
        case .laser: cursor = LaserPointer.cursor
        default: cursor = .crosshair
        }
        addCursorRect(visibleRect, cursor: readOnly ? .arrow : cursor)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow,
                                                         .inVisibleRect, .enabledDuringMouseDrag], owner: self)
        tracking = area
        addTrackingArea(area)
        if mode == .laser, let window {
            let point = convert(window.mouseLocationOutsideOfEventStream, from: nil)
            laser.hover(at: visibleRect.contains(point) ? point : nil)
        }
    }

    override func mouseMoved(with event: NSEvent) {
        if mode == .laser { laser.hover(at: convert(event.locationInWindow, from: nil)) }
    }

    override func mouseEntered(with event: NSEvent) { mouseMoved(with: event) }
    override func mouseExited(with event: NSEvent) { laser.hover(at: nil) }

    func show(_ next: InkPage, mode: DrawingMode, selection: DrawingSelection) {
        if mode != self.mode || next.id != page?.id {
            clearGesture()
            self.mode = mode
            laser.clear()
            if mode == .laser && !readOnly {
                laser.wantsLayer = true
                laser.frame = bounds
                laser.autoresizingMask = [.width, .height]
                if laser.superview == nil { addSubview(laser) }
            } else {
                laser.removeFromSuperview()
            }
            window?.invalidateCursorRects(for: self)
            updateTrackingAreas()
        }
        if self.selection != selection {
            self.selection = selection
            needsDisplay = true
        }
        guard next != page else { return }
        if next.id != page?.id || next.pdf != page?.pdf {
            if let reference = next.pdf, let url = book?.pdfURL(for: reference.documentID) {
                backdrop = try? PDFBackdrop(url: url, reference: reference, reusing: session?.activeBackdrop)
                setAccessibilityLabel("\(reference.fileName), PDF page \(reference.pageNumber)")
            } else {
                backdrop = nil
                setAccessibilityLabel("Drawing paper")
            }
            session?.activeBackdrop = backdrop
        }
        if let old = page, old.id == next.id, next.strokes.count == old.strokes.count + 1,
           next.strokes.starts(with: old.strokes), let last = next.strokes.last {
            paths.append(InkPath(last))
        } else if next.strokes != page?.strokes {
            paths = next.strokes.map(InkPath.init)
        }
        page = next
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext, let page = movePreview?.page ?? page else { return }
        context.saveGState()
        context.clip(to: dirtyRect)
        context.scaleBy(x: scale, y: scale)
        let dirty = context.boundingBoxOfClipPath
        if let backdrop {
            let pixels = scale * (window?.backingScaleFactor ?? 1)
            backdrop.paint(in: context, size: page.canvasSize, pixelScale: pixels)
        } else if let reference = page.pdf {
            drawUnavailablePDF(reference, in: context)
        } else {
            InkRenderer.drawPaper(page.paper, in: context)
        }
        for item in page.objects where item.id != editor.editingID {
            if let preview, item.id == preview.id { renderer.paint(preview, in: context) }
            else { renderer.paint(item, in: context) }
        }
        if case .create = drag, let preview { renderer.paint(preview, in: context) }
        // Multiply highlights directly onto the slide when possible. Isolate ink
        // whenever there are cuts so the eraser can never wipe out the PDF.
        let isolate = live?.tool == .eraser || page.strokes.contains { $0.tool == .eraser || $0.eraserMasks != nil }
        if isolate { context.beginTransparencyLayer(auxiliaryInfo: nil) }
        for path in movePreview?.paths ?? paths where path.bounds.intersects(dirty) { path.paint(in: context) }
        if let live { InkPath(live).paint(in: context) }
        if isolate { context.endTransparencyLayer() }
        if !readOnly {
            paintSelection(movePreview?.selection ?? selection, on: page, in: context)
        }
        context.restoreGState()
    }

    private func drawUnavailablePDF(_ reference: PDFPageReference, in context: CGContext) {
        context.setFillColor(CGColor(gray: 0.98, alpha: 1))
        context.fill(CGRect(origin: .zero, size: pageSize))
        let message = "PDF unavailable · " + reference.fileName + " · Page " + String(reference.pageNumber)
            + "\nRestore the PDFs folder from your Folio backup to see the original page."
        let text = NSAttributedString(string: message, attributes: [
            .font: NSFont.systemFont(ofSize: 18, weight: .medium),
            .foregroundColor: NSColor.darkGray
        ])
        text.draw(in: CGRect(x: 22, y: 22, width: max(0, pageSize.width - 44), height: 150))
    }

    private func handles(_ object: PageObject) -> [CGPoint] {
        if object.shape?.isLine == true {
            return [object.endpoints.0, object.endpoints.1]
        }
        let r = object.frame
        return [CGPoint(x: r.minX, y: r.minY), CGPoint(x: r.maxX, y: r.minY),
                CGPoint(x: r.maxX, y: r.maxY), CGPoint(x: r.minX, y: r.maxY)]
    }

    private func paintSelection(_ selection: DrawingSelection, on page: InkPage, in context: CGContext) {
        let item = preview ?? (selection.count == 1 ? page.objects.first { selection.objectIDs.contains($0.id) } : nil)
        let accent = CGColor(srgbRed: 0.82, green: 0.34, blue: 0.16, alpha: 1)
        context.setStrokeColor(accent)
        context.setLineWidth(1.2 / scale)
        context.setLineDash(phase: 0, lengths: [4 / scale, 3 / scale])
        if let marquee {
            context.setFillColor(accent.copy(alpha: 0.09) ?? accent)
            context.fill(marquee)
            context.stroke(marquee)
        }
        if let item {
            if item.shape?.isLine != true { context.stroke(item.frame) }
        } else {
            let box = selection.bounds(in: page)
            if !box.isNull {
                context.stroke(box.insetBy(dx: -3 / scale, dy: -3 / scale))
                if movePreview != nil && selection.count > 100 { return }
                context.setLineDash(phase: 0, lengths: [])
                context.setStrokeColor(accent.copy(alpha: 0.25) ?? accent)
                context.setFillColor(accent.copy(alpha: 0.1) ?? accent)
                context.setLineWidth(4 / scale)
                context.setLineJoin(.round)
                for path in selection.inkOutlines(in: page) {
                    context.addPath(path)
                    context.drawPath(using: .fillStroke)
                }
                for object in page.objects where selection.objectIDs.contains(object.id) {
                    context.setLineWidth(2 / scale)
                    context.stroke(object.frame)
                }
            }
            return
        }
        guard let item else { return }
        context.setLineDash(phase: 0, lengths: [])
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.setLineWidth(1.6 / scale)
        let radius = 4.4 / scale
        for point in handles(item) {
            context.addEllipse(in: CGRect(x: point.x - radius, y: point.y - radius,
                                          width: 2 * radius, height: 2 * radius))
            context.drawPath(using: .fillStroke)
        }
    }

    func finishText() { editor.finish() }
    func cancelText() { editor.cancel() }

    func updateTextStyle(color: Int, fontSize: CGFloat, bold: Bool) {
        editor.updateStyle(color: color, fontSize: fontSize, bold: bold)
    }

    func editText(_ item: PageObject) {
        guard !readOnly, let session, item.text != nil else { return }
        editor.finish()
        session.beginText(item)
        editor.begin(item, in: self, scale: scale, pageSize: pageSize, onCommit: { [weak self, weak session] object in
            session?.endText(object)
            self?.needsDisplay = true
        }, onCancel: { [weak self, weak session] in
            session?.endText(nil)
            self?.needsDisplay = true
        }, onChange: { [weak session] in session?.previewText($0) })
        needsDisplay = true
    }

    private func paperPoint(_ location: NSPoint) -> CGPoint {
        let local = convert(location, from: nil)
        return CGPoint(x: min(max(0, local.x / scale), pageSize.width),
                       y: min(max(0, local.y / scale), pageSize.height))
    }

    override func tabletProximity(with event: NSEvent) {
        flippedStylus = event.isEnteringProximity && event.pointingDeviceType == .eraser
    }

    override func tabletPoint(with event: NSEvent) {
        if live != nil { sample(event) }
    }

    override func mouseDown(with event: NSEvent) {
        guard !readOnly, let session else { return }
        takeFocus()
        let point = paperPoint(event.locationInWindow)
        if session.correction != nil { session.correction = nil }
        switch session.mode {
        case .laser:
            laser.start(at: convert(event.locationInWindow, from: nil))
        case .ink:
            live = flippedStylus && event.subtype == .tabletPoint
                ? InkStroke(tool: .eraser, color: 0, width: 26) : brush
            sample(event)
        case .shape(let shape):
            drag = .create(shape, point)
        case .text:
            if let existing = session.page.objects.last(where: { $0.text != nil && $0.frame.contains(point) }) {
                editText(existing)
            } else {
                var item = PageObject(.text(""), frame: CGRect(origin: point, size: CGSize(width: 320, height: 50)),
                                      color: session.textColor)
                item.fontSize = session.textSize
                item.bold = session.textBold
                editText(CanvasText.fitted(item, pageSize: pageSize))
            }
        case .select:
            beginSelection(at: point, with: event, in: session)
        }
    }

    private func beginSelection(at point: CGPoint, with event: NSEvent, in session: DrawingSession) {
        let shift = event.modifierFlags.contains(.shift)
        let forceBox = event.modifierFlags.contains(.option)
        let current = session.selection
        if !shift, !forceBox, let item = session.selected,
           let index = handles(item).firstIndex(where: { hypot($0.x-point.x, $0.y-point.y) < 9 / scale }) {
            drag = .resize(item, index)
            return
        }

        let page = session.page
        var hit = DrawingSelection()
        if !forceBox {
            if let i = DrawingSelection.stroke(at: point, tolerance: 4 / scale, in: page) {
                hit.strokes.insert(i)
            } else if let item = page.objects.last(where: { $0.contains(point, slop: 4 / scale) }) {
                if item.text != nil, event.clickCount == 2 { editText(item); return }
                hit.objectIDs.insert(item.id)
            }
        }
        if shift && !hit.isEmpty {
            session.selection.toggle(hit)
        } else if !forceBox && !shift && (!current.strokes.isDisjoint(with: hit.strokes) ||
            !current.objectIDs.isDisjoint(with: hit.objectIDs) ||
            (hit.isEmpty && current.count > 1 && current.bounds(in: page).contains(point))) {
            drag = .move(current, point)
        } else if !hit.isEmpty {
            session.selection = hit
            drag = .move(hit, point)
        } else {
            let base = shift ? current : DrawingSelection()
            session.selection = base
            drag = .marquee(point, base)
        }
    }

    private func updateObject(_ event: NSEvent) {
        guard let drag, !readOnly else { return }
        let point = paperPoint(event.locationInWindow)
        let shift = event.modifierFlags.contains(.shift)
        switch drag {
        case .create(let shape, let start):
            var end = point
            if shift && shape.isLine {
                if abs(point.x - start.x) > abs(point.y - start.y) { end.y = start.y }
                else { end.x = start.x }
            }
            preview = .drawn(shape, from: start, to: end, color: brush.color, width: brush.width,
                             filled: filled, pageSize: pageSize)
        case .marquee(let start, _):
            marquee = CGRect(x: start.x, y: start.y, width: point.x - start.x, height: point.y - start.y).standardized
        case .move(let selection, let start):
            guard var copy = session?.page else { return }
            let delta = CGPoint(x: point.x - start.x, y: point.y - start.y)
            if hypot(delta.x, delta.y) * scale < 1.5 { movePreview = nil; needsDisplay = true; return }
            let moved = selection.move(by: delta, in: &copy)
            let updated = copy.strokes.enumerated().map { i, stroke in
                paths.indices.contains(i) && paths[i].stroke == stroke ? paths[i] : InkPath(stroke)
            }
            movePreview = (copy, moved, updated, delta)
        case .resize(var item, let handle):
            if let shape = item.shape, shape.isLine {
                let from = handle == 0 ? point : item.endpoints.0
                let to = handle == 1 ? point : item.endpoints.1
                guard hypot(to.x-from.x, to.y-from.y) >= 5 else { return }
                let id = item.id
                item = .drawn(shape, from: from, to: to, color: item.color, width: item.width,
                              filled: item.filled, pageSize: pageSize)
                item.id = id
            } else {
                item.resize(from: handles(item)[(handle + 2) % 4], to: point, proportional: shift, pageSize: pageSize)
                if item.text != nil { item = CanvasText.fitted(item, pageSize: pageSize) }
            }
            preview = item
        }
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        if mode == .laser { laser.drag(to: convert(event.locationInWindow, from: nil)); return }
        if drag != nil { updateObject(event) } else { sample(event) }
    }

    override func mouseUp(with event: NSEvent) {
        if mode == .laser { laser.end(at: convert(event.locationInWindow, from: nil)); return }
        if live != nil { sample(event) }
        if drag != nil { updateObject(event) }
        finish()
    }

    override func resignFirstResponder() -> Bool {
        finish()
        return super.resignFirstResponder()
    }

    private func clearGesture() {
        live = nil
        drag = nil
        preview = nil
        marquee = nil
        movePreview = nil
        needsDisplay = true
    }

    private func finish() {
        let stroke = live, gesture = drag, result = preview
        let box = marquee, offset = movePreview?.offset
        clearGesture()
        guard !readOnly, let session, session.page.id == page?.id else { return }
        if let stroke, stroke.count > 0 { session.commit(stroke, autoShape: autoShape) }
        if case .move = gesture, let offset { session.moveSelection(by: offset) }
        if case .marquee(_, var base) = gesture, let box, box.width > 1, box.height > 1 {
            base.toggle(.marquee(box, in: session.page))
            session.selection = base
        }
        guard let gesture, var item = result else { return }
        if case .create(let shape, let start) = gesture {
            // A single click places a useful default size. A drag sizes the shape directly.
            if max(item.frame.width, item.frame.height) < 6 ||
                (!shape.isLine && min(item.frame.width, item.frame.height) < 4) {
                item.frame.size = shape.defaultSize
                item.move(to: CGPoint(x: start.x - item.frame.width / 2, y: start.y - item.frame.height / 2),
                          pageSize: pageSize)
            }
            session.insert(item)
        } else if item.id == session.selected?.id {
            session.changeSelection { $0 = item }
        }
    }

    override func keyDown(with event: NSEvent) {
        guard !readOnly, let session else { return super.keyDown(with: event) }
        if event.keyCode == 53 {
            clearGesture()
            if session.mode == .laser { session.toggleLaser() }
            else { session.choose(.select) }
            return
        }
        if event.modifierFlags.intersection([.control, .option, .command]).isEmpty, !event.isARepeat {
            switch event.charactersIgnoringModifiers?.lowercased() {
            case "l": session.toggleLaser(); return
            case "t": session.choose(.text); return
            case "v": session.choose(.select); return
            default: break
            }
        }
        // Presentation remotes commonly send arrow keys or Page Up / Page Down.
        // Keep arrow-key nudging available while an annotation is selected.
        if live == nil, drag == nil, session.pages.count > 1,
           event.modifierFlags.intersection([.control, .option, .command, .shift]).isEmpty {
            switch event.keyCode {
            case 116: session.go(-1); return
            case 121: session.go(1); return
            case 123 where session.selection.isEmpty: session.go(-1); return
            case 124 where session.selection.isEmpty: session.go(1); return
            default: break
            }
        }
        guard !session.selection.isEmpty else { return super.keyDown(with: event) }
        let amount: CGFloat = event.modifierFlags.contains(.shift) ? 10 : 1
        var offset = CGPoint.zero
        switch event.keyCode {
        case 51, 117: session.deleteSelection(); return
        case 123: offset.x = -amount
        case 124: offset.x = amount
        case 125: offset.y = amount
        case 126: offset.y = -amount
        default: return super.keyDown(with: event)
        }
        session.moveSelection(by: offset)
    }

    override func selectAll(_ sender: Any?) {
        guard !readOnly, let session else { return }
        session.choose(.select)
        session.selection = .marquee(.infinite, in: session.page)
    }

    @objc func paste(_ sender: Any?) {
        guard !readOnly, let image = FolioImage.read(.general) else { NSSound.beep(); return }
        session?.insertImage(image)
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        readOnly ? [] : .copy
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard !readOnly, let session else { return false }
        let pasteboard = sender.draggingPasteboard
        if let files = pasteboard.readObjects(forClasses: [NSURL.self],
                                               options: [.urlReadingFileURLsOnly: true]) as? [URL],
           let url = files.first, url.pathExtension.lowercased() == "pdf", let book {
            guard !book.importingPDF else { return false }
            book.importPDF(from: url, into: session)
            return true
        }
        guard let image = FolioImage.read(pasteboard) else { return false }
        session.insertImage(image, at: paperPoint(sender.draggingLocation))
        return true
    }

    private func sample(_ event: NSEvent) {
        guard let count = live?.count, !readOnly else { return }
        let local = convert(event.locationInWindow, from: nil)
        let location = CGPoint(x: local.x / scale, y: local.y / scale)
        var rect = CGRect(origin: location, size: .zero)
        if count > 0, let last = live?[count - 1].location {
            if hypot(last.x - location.x, last.y - location.y) < 0.32 { return }
            rect = rect.union(CGRect(origin: last, size: .zero))
            if count > 1, let before = live?[count - 2].location {
                rect = rect.union(CGRect(origin: before, size: .zero))
            }
        }
        let tablet = event.type == .tabletPoint || event.subtype == .tabletPoint
        let pressure = tablet ? CGFloat(event.pressure) : nil
        live?.append(location, pressure: pressure)
        let padding = (live?.width ?? 0) + 4
        let transform = CGAffineTransform(scaleX: scale, y: scale)
        setNeedsDisplay(rect.insetBy(dx: -padding, dy: -padding).applying(transform))
    }
}
