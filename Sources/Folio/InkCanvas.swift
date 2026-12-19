import SwiftUI
import FolioCore

struct InkCanvas: NSViewRepresentable {
    @ObservedObject var session: DrawingSession
    let brush: InkStroke
    let readOnly: Bool
    let autoShape: Bool
    let filled: Bool

    func makeNSView(context: Context) -> InkView {
        let view = InkView()
        view.setAccessibilityElement(true)
        view.setAccessibilityRole(.group)
        view.setAccessibilityLabel("Drawing paper")
        view.registerForDraggedTypes([.fileURL, .tiff, .png])
        return view
    }

    func updateNSView(_ view: InkView, context: Context) {
        view.session = session
        session.canvas = view
        view.brush = brush
        view.readOnly = readOnly
        view.autoShape = autoShape
        view.filled = filled
        view.show(session.page, mode: session.mode, selected: session.selectedID)
    }
}

final class InkView: NSView {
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
    private var selected: UUID?
    private let renderer = PageRenderer()
    private var drag: Drag?
    private var preview: PageObject?

    private enum Drag {
        case create(PageShape, CGPoint)
        case move(PageObject, CGPoint)
        case resize(PageObject, Int)
    }

    private var scale: CGFloat { max(bounds.width, 1) / InkPage.size.width }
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

    override func resetCursorRects() {
        addCursorRect(visibleRect, cursor: readOnly || mode == .select ? .arrow : .crosshair)
    }

    func show(_ next: InkPage, mode: DrawingMode, selected: UUID?) {
        let changed = mode != self.mode || self.selected != selected
        if changed || next.id != page?.id {
            self.mode = mode
            self.selected = selected
            window?.invalidateCursorRects(for: self)
            needsDisplay = true
        }
        guard next != page else { return }
        if next.id != page?.id {
            live = nil
            drag = nil
            preview = nil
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
        guard let context = NSGraphicsContext.current?.cgContext, let page else { return }
        context.saveGState()
        context.clip(to: dirtyRect)
        context.scaleBy(x: scale, y: scale)
        let dirty = context.boundingBoxOfClipPath
        InkRenderer.drawPaper(page.paper, in: context)
        for item in page.objects {
            if let preview, item.id == preview.id { renderer.paint(preview, in: context) }
            else { renderer.paint(item, in: context) }
        }
        if case .create = drag, let preview { renderer.paint(preview, in: context) }
        // Only pen strokes live on the erasable layer.
        context.beginTransparencyLayer(auxiliaryInfo: nil)
        for path in paths where path.bounds.intersects(dirty) { path.paint(in: context) }
        if let live { InkPath(live).paint(in: context) }
        context.endTransparencyLayer()
        if !readOnly, let item = preview ?? page.objects.first(where: { $0.id == selected }) {
            paintSelection(item, in: context)
        }
        context.restoreGState()
    }

    private func handles(_ object: PageObject) -> [CGPoint] {
        if object.shape?.isLine == true {
            return [object.endpoints.0, object.endpoints.1]
        }
        let r = object.frame
        return [CGPoint(x: r.minX, y: r.minY), CGPoint(x: r.maxX, y: r.minY),
                CGPoint(x: r.maxX, y: r.maxY), CGPoint(x: r.minX, y: r.maxY)]
    }

    private func paintSelection(_ item: PageObject, in context: CGContext) {
        let accent = CGColor(srgbRed: 0.82, green: 0.34, blue: 0.16, alpha: 1)
        context.setStrokeColor(accent)
        if item.shape?.isLine != true {
            context.setLineDash(phase: 0, lengths: [4/scale, 3/scale])
            context.setLineWidth(1 / scale)
            context.stroke(item.frame)
            context.setLineDash(phase: 0, lengths: [])
        }
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.setLineWidth(1.6 / scale)
        let radius = 4.4 / scale
        for point in handles(item) {
            context.addEllipse(in: CGRect(x: point.x - radius, y: point.y - radius,
                                          width: 2 * radius, height: 2 * radius))
            context.drawPath(using: .fillStroke)
        }
    }

    private func paperPoint(_ location: NSPoint) -> CGPoint {
        let local = convert(location, from: nil)
        return CGPoint(x: min(max(0, local.x / scale), InkPage.size.width),
                       y: min(max(0, local.y / scale), InkPage.size.height))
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
        session.correction = nil
        switch session.mode {
        case .ink:
            live = flippedStylus && event.subtype == .tabletPoint
                ? InkStroke(tool: .eraser, color: 0, width: 26) : brush
            sample(event)
        case .shape(let shape):
            drag = .create(shape, point)
        case .select:
            if let item = session.selected,
               let index = handles(item).firstIndex(where: { hypot($0.x-point.x, $0.y-point.y) < 10 / scale }) {
                drag = .resize(item, index)
            } else if let hit = page?.objects.last(where: { $0.contains(point, slop: 5 / scale) }) {
                session.selectedID = hit.id
                drag = .move(hit, point)
            } else {
                session.selectedID = nil
            }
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
            preview = .drawn(shape, from: start, to: end, color: brush.color, width: brush.width, filled: filled)
        case .move(var item, let start):
            item.move(to: CGPoint(x: item.frame.minX + (point.x - start.x),
                                  y: item.frame.minY + (point.y - start.y)))
            preview = item
        case .resize(var item, let handle):
            if let shape = item.shape, shape.isLine {
                let from = handle == 0 ? point : item.endpoints.0
                let to = handle == 1 ? point : item.endpoints.1
                guard hypot(to.x-from.x, to.y-from.y) >= 5 else { return }
                let id = item.id
                item = .drawn(shape, from: from, to: to, color: item.color, width: item.width, filled: item.filled)
                item.id = id
            } else {
                item.resize(from: handles(item)[(handle + 2) % 4], to: point, proportional: shift)
            }
            preview = item
        }
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        if drag != nil { updateObject(event) } else { sample(event) }
    }

    override func mouseUp(with event: NSEvent) {
        if live != nil { sample(event) }
        if drag != nil { updateObject(event) }
        finish()
    }

    override func resignFirstResponder() -> Bool {
        finish()
        return super.resignFirstResponder()
    }

    private func finish() {
        let stroke = live, gesture = drag, result = preview
        live = nil
        drag = nil
        preview = nil
        needsDisplay = true
        guard !readOnly, let session, session.page.id == page?.id else { return }
        if let stroke, stroke.count > 0 { session.commit(stroke, autoShape: autoShape) }
        guard let gesture, var item = result else { return }
        if case .create(let shape, let start) = gesture {
            // A single click places a useful default size. A drag sizes the shape directly.
            if max(item.frame.width, item.frame.height) < 6 ||
                (!shape.isLine && min(item.frame.width, item.frame.height) < 4) {
                item.frame.size = shape.defaultSize
                item.move(to: CGPoint(x: start.x - item.frame.width / 2, y: start.y - item.frame.height / 2))
            }
            session.insert(item)
        } else if item.id == session.selectedID {
            session.changeSelection { $0 = item }
        }
    }

    override func keyDown(with event: NSEvent) {
        guard !readOnly, let session else { return super.keyDown(with: event) }
        if event.keyCode == 53 {
            live = nil
            drag = nil
            preview = nil
            session.choose(.select)
            needsDisplay = true
            return
        }
        guard session.selected != nil else { return super.keyDown(with: event) }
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
        session.changeSelection { item in
            item.move(to: CGPoint(x: item.frame.minX + offset.x, y: item.frame.minY + offset.y))
        }
    }

    @objc func paste(_ sender: Any?) {
        guard !readOnly, let image = FolioImage.read(.general) else { NSSound.beep(); return }
        session?.insertImage(image)
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        readOnly ? [] : .copy
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard !readOnly, let session, let image = FolioImage.read(sender.draggingPasteboard) else { return false }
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
