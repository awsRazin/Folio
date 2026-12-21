import AppKit
import FolioCore

/// Text is laid out in paper coordinates, both while typing and when rendering a PDF.
enum CanvasText {
    fileprivate static let inset = NSSize(width: 6, height: 4)

    fileprivate static func contentWidth(_ width: CGFloat) -> CGFloat {
        max(1, width - inset.width * 2)
    }

    fileprivate static func font(_ item: PageObject) -> NSFont {
        NSFont.systemFont(ofSize: item.fontSize ?? 28, weight: item.bold == true ? .bold : .regular)
    }

    fileprivate static func color(_ item: PageObject) -> NSColor {
        NSColor(srgbRed: CGFloat((item.color >> 16) & 255) / 255,
                green: CGFloat((item.color >> 8) & 255) / 255,
                blue: CGFloat(item.color & 255) / 255, alpha: 1)
    }

    // Use the same layout engine as the editor so fallback fonts, emoji and
    // mixed scripts have the same line heights on screen and in exported PDFs.
    @discardableResult
    private static func layout(_ string: String, item: PageObject, width: CGFloat,
                               drawAt origin: CGPoint? = nil) -> CGFloat {
        let text = NSTextStorage(string: string, attributes: [.font: font(item), .foregroundColor: color(item)])
        let manager = NSLayoutManager()
        let container = NSTextContainer(size: CGSize(width: contentWidth(width), height: .greatestFiniteMagnitude))
        container.lineFragmentPadding = 0
        text.addLayoutManager(manager)
        manager.addTextContainer(container)
        return withExtendedLifetime(text) {
            let range = manager.glyphRange(for: container)
            if let origin { manager.drawGlyphs(forGlyphRange: range, at: origin) }
            return manager.usedRect(for: container).height
        }
    }

    static func fitted(_ item: PageObject, pageSize: CGSize = InkPage.size) -> PageObject {
        guard var string = item.text else { return item }
        var result = item
        let minimum = max(40, font(item).pointSize * 1.4 + inset.width * 2)
        let width = min(pageSize.width, max(minimum, item.frame.width))
        // Reserve a line for the insertion point in a new box or following a newline.
        if string.isEmpty || string.last?.isNewline == true { string.append("\u{200b}") }
        let height = ceil(layout(string, item: item, width: width)) + inset.height * 2 + 2
        result.frame.size = CGSize(width: width, height: min(pageSize.height, height))
        result.move(to: item.frame.origin, pageSize: pageSize)
        return result
    }

    static func paint(_ item: PageObject, in context: CGContext) {
        guard let string = item.text, !string.isEmpty else { return }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
        context.saveGState()
        defer {
            context.restoreGState()
            NSGraphicsContext.restoreGraphicsState()
        }
        context.clip(to: item.frame)
        let rect = item.frame.insetBy(dx: inset.width, dy: inset.height)
        layout(string, item: item, width: item.frame.width, drawAt: rect.origin)
    }
}

@MainActor
final class CanvasTextEditor: NSObject, NSTextViewDelegate {
    private static weak var active: CanvasTextEditor?
    private var field: LabelInput?
    private var overlay: NSScrollView?
    private var scale: CGFloat = 1
    private var pageSize = InkPage.size
    private var onCommit: ((PageObject) -> Void)?
    private var onCancel: (() -> Void)?
    private var onChange: ((PageObject) -> Void)?
    private(set) var draft: PageObject?
    var isEditing: Bool { draft != nil }
    var editingID: UUID? { draft?.id }
    private var wasEmpty = false

    static func finishActive() { active?.finish() }

    func begin(_ item: PageObject, in parent: NSView, scale: CGFloat, pageSize: CGSize = InkPage.size,
               onCommit: @escaping (PageObject) -> Void, onCancel: @escaping () -> Void,
               onChange: ((PageObject) -> Void)? = nil) {
        guard let initial = item.text, let window = parent.window else { onCancel(); return }
        Self.finishActive()
        Self.active = self
        self.onCommit = onCommit
        self.onCancel = onCancel
        self.onChange = onChange
        self.scale = scale
        self.pageSize = pageSize
        wasEmpty = initial.isEmpty
        draft = CanvasText.fitted(item, pageSize: pageSize)

        let scroll = LabelBox()
        scroll.appearance = NSAppearance(named: .aqua)
        scroll.drawsBackground = false
        overlay = scroll
        parent.addSubview(scroll)
        layout()

        let view = LabelInput(frame: scroll.contentView.bounds)
        field = view
        view.isRichText = false
        view.importsGraphics = false
        view.allowsUndo = true
        view.drawsBackground = false
        view.usesAdaptiveColorMappingForDarkAppearance = false
        view.isVerticallyResizable = true
        view.isHorizontallyResizable = false
        view.minSize = .zero
        view.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        view.autoresizingMask = [.width]
        view.textContainerInset = CanvasText.inset
        view.textContainer?.lineFragmentPadding = 0
        view.textContainer?.widthTracksTextView = false
        view.textContainer?.size.width = CanvasText.contentWidth(scroll.bounds.width)
        view.setAccessibilityLabel("Drawing text")
        view.string = initial
        view.font = CanvasText.font(item)
        view.textColor = CanvasText.color(item)
        view.insertionPointColor = .black
        scroll.documentView = view
        view.delegate = self
        view.editor = self
        NotificationCenter.default.addObserver(self, selector: #selector(saveBeforeClose),
                                               name: NSWindow.willCloseNotification, object: window)
        // TextKit can replace storage during undo without sending textDidChange.
        for name: Notification.Name in [.NSUndoManagerDidUndoChange, .NSUndoManagerDidRedoChange] {
            NotificationCenter.default.addObserver(self, selector: #selector(textDidChange(_:)),
                                                   name: name, object: view.undoManager)
        }
        window.makeFirstResponder(view)
        let mouse = view.convert(window.mouseLocationOutsideOfEventStream, from: nil)
        let index = view.bounds.contains(mouse) ? view.characterIndexForInsertion(at: mouse) : initial.utf16.count
        view.setSelectedRange(NSRange(location: index, length: 0))
        view.scrollRangeToVisible(view.selectedRange())
    }

    private func layout() {
        guard let draft, let overlay, scale > 0 else { return }
        // Scaling the bounds rather than the font preserves wrapping at every zoom.
        overlay.frame = draft.frame.applying(CGAffineTransform(scaleX: scale, y: scale))
        overlay.bounds = NSRect(origin: .zero, size: draft.frame.size)
        overlay.needsDisplay = true
        field?.textContainer?.size.width = CanvasText.contentWidth(draft.frame.width)
    }

    func updateScale(_ scale: CGFloat) {
        guard scale > 0, self.scale != scale else { return }
        self.scale = scale
        layout()
    }

    func textDidChange(_ notification: Notification) {
        guard let field, var item = draft else { return }
        item.content = .text(field.string)
        update(item)
    }

    func updateStyle(color: Int, fontSize: CGFloat, bold: Bool) {
        guard let field, var item = draft else { return }
        item.color = color
        item.fontSize = fontSize
        item.bold = bold
        guard item != draft else { return }
        field.font = CanvasText.font(item)
        field.textColor = CanvasText.color(item)
        update(item)
    }

    private func update(_ item: PageObject) {
        let next = CanvasText.fitted(item, pageSize: pageSize)
        if next == draft { return }
        draft = next
        layout()
        onChange?(next)
    }

    @objc private func saveBeforeClose(_ notification: Notification) { finish() }

    func finish() { end(cancelled: false) }
    func cancel() { end(cancelled: true) }

    private func end(cancelled: Bool) {
        guard var result = draft, let field else { return }
        let commit = onCommit, discard = onCancel
        draft = nil
        Self.active = nil
        NotificationCenter.default.removeObserver(self)
        onCommit = nil
        onChange = nil
        onCancel = nil
        self.field = nil
        field.editor = nil
        field.delegate = nil
        field.unmarkText()
        field.undoManager?.removeAllActions()
        result.content = .text(field.string)
        if field.window?.firstResponder === field {
            field.window?.makeFirstResponder(overlay?.superview)
        }
        overlay?.removeFromSuperview()
        overlay = nil
        if cancelled || (wasEmpty && field.string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) {
            discard?()
        } else {
            commit?(CanvasText.fitted(result, pageSize: pageSize))
        }
    }
}

private final class LabelBox: NSScrollView {
    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let lineWidth = 1.5 * bounds.width / max(1, frame.width)
        let box = NSBezierPath(roundedRect: bounds.insetBy(dx: lineWidth / 2, dy: lineWidth / 2),
                               xRadius: 5, yRadius: 5)
        NSColor(white: 1, alpha: 0.96).setFill()
        box.fill()
        NSColor(srgbRed: 0.82, green: 0.34, blue: 0.16, alpha: 1).setStroke()
        box.lineWidth = lineWidth
        box.stroke()
    }
}

private final class LabelInput: NSTextView {
    weak var editor: CanvasTextEditor?
    private let history = UndoManager()
    override var undoManager: UndoManager? { history }

    override func resignFirstResponder() -> Bool {
        guard super.resignFirstResponder() else { return false }
        editor?.finish()
        return true
    }

    override func cancelOperation(_ sender: Any?) { editor?.cancel() }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.contains(.command), event.keyCode == 36 || event.keyCode == 76 {
            editor?.finish()
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}
