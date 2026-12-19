import AppKit
import SwiftUI
import FolioCore
import UniformTypeIdentifiers

enum EditorAction: Hashable {
    case body, heading, subheading, bold, italic, underline, strikethrough
    case bullet, numbered, checklist, quote

    fileprivate func marker(number: Int) -> String {
        switch self {
        case .bullet: return "• "
        case .numbered: return "\(number). "
        case .checklist: return "☐ "
        case .quote: return "│ "
        default: return ""
        }
    }
}

@MainActor
final class EditorController: ObservableObject {
    @Published fileprivate(set) var active: Set<EditorAction> = []
    fileprivate weak var view: NoteTextView?

    func focus() {
        guard let view else { return }
        view.window?.makeFirstResponder(view)
    }

    func perform(_ action: EditorAction) {
        guard let view, view.isEditable else { return }
        focus()
        view.apply(action)
    }

    func insertImage(_ image: NSImage, isSticker: Bool = false) {
        guard let view, view.isEditable else { return }
        focus()
        if !view.insertImages([image], isSticker: isSticker) { NSSound.beep() }
    }

    static func hasImages(_ note: FolioNote) -> Bool {
        note.rtf != nil && note.body.utf16.contains(0xFFFC)
    }

    static func richText(for note: FolioNote) -> NSAttributedString {
        Typography.content(for: note)
    }

    static func initialRTF(for body: String) -> Data? {
        let subheadings: Set<String> = [
            "Make it yours", "A few shortcuts", "Top priorities", "Things to remember", "A win to celebrate",
            "The idea", "Who would this help?", "What could I try in an afternoon?",
            "Date and attendees", "Agenda", "Decisions", "Next steps"
        ]
        let text = NSMutableAttributedString(string: body, attributes: Typography.base)
        let string = body as NSString
        var start = 0
        while start < string.length {
            let range = string.paragraphRange(for: NSRange(location: start, length: 0))
            let line = string.substring(with: range).trimmingCharacters(in: .newlines)
            if subheadings.contains(line) {
                text.addAttribute(.font, value: Typography.subheading, range: range)
            } else if line.hasPrefix("☐ ") || line.hasPrefix("☑ ") {
                text.addAttributes(Typography.checkbox, range: NSRange(location: start, length: 1))
            }
            start = NSMaxRange(range)
        }
        return text.encodedRTF
    }
}

@MainActor
struct RichEditor: NSViewRepresentable {
    let note: FolioNote
    let controller: EditorController
    let onChange: (String, Data?) -> Void

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        let view = NoteTextView(frame: NSRect(origin: .zero, size: scroll.contentSize))
        view.drawsBackground = false
        view.isRichText = true
        view.importsGraphics = true
        view.allowsUndo = true
        view.usesFindBar = true
        view.usesAdaptiveColorMappingForDarkAppearance = true
        view.isAutomaticLinkDetectionEnabled = true
        view.defaultParagraphStyle = Typography.paragraph
        view.isVerticallyResizable = true
        view.isHorizontallyResizable = false
        view.minSize = .zero
        view.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        view.autoresizingMask = [.width]
        view.textContainerInset = NSSize(width: 0, height: 4)
        view.textContainer?.lineFragmentPadding = 0
        view.textContainer?.containerSize = NSSize(width: scroll.contentSize.width, height: CGFloat.greatestFiniteMagnitude)
        view.textContainer?.widthTracksTextView = true
        view.delegate = view
        scroll.documentView = view
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let view = scroll.documentView as? NoteTextView else { return }
        controller.view = view
        view.controller = controller
        view.display(note)
        view.onChange = onChange
    }
}

private typealias Attributes = [NSAttributedString.Key: Any]

@MainActor
private enum Typography {
    static let body = NSFont.systemFont(ofSize: 16.5)
    static let heading = NSFont.systemFont(ofSize: 24, weight: .bold)
    static let subheading = NSFont.systemFont(ofSize: 20, weight: .semibold)
    static let paragraph: NSParagraphStyle = {
        let style = NSMutableParagraphStyle()
        style.lineSpacing = 4
        style.paragraphSpacing = 6
        style.tabStops = [NSTextTab(textAlignment: .left, location: 62)]
        style.defaultTabInterval = 62
        return style
    }()
    static let base: Attributes = [
        .font: body, .paragraphStyle: paragraph,
        .foregroundColor: NSColor(srgbRed: 0.22, green: 0.21, blue: 0.20, alpha: 1)
    ]
    static let checkbox: Attributes = [
        .font: NSFont.systemFont(ofSize: 18),
        .foregroundColor: NSColor(srgbRed: 0.75, green: 0.33, blue: 0.20, alpha: 1),
        .kern: 2
    ]

    static func prefix(_ marker: String, newline: Bool = false) -> NSAttributedString {
        let text = NSMutableAttributedString(string: (newline ? "\n" : "") + marker, attributes: base)
        if marker == "☐ " {
            text.addAttributes(checkbox, range: NSRange(location: newline ? 1 : 0, length: 1))
        }
        return text
    }

    static func content(for note: FolioNote) -> NSAttributedString {
        let rich = note.rtf.flatMap { data -> NSMutableAttributedString? in
            if EditorController.hasImages(note),
               let text = NSMutableAttributedString(rtfd: data, documentAttributes: nil) { return text }
            return NSMutableAttributedString(rtf: data, documentAttributes: nil)
        }
        guard let text = rich,
              text.string == note.body || text.string == note.body.replacingOccurrences(of: "\r\n", with: "\n")
                .replacingOccurrences(of: "\r", with: "\n")
                .replacingOccurrences(of: "\u{2029}", with: "\n")
                || text.containsAttachments(in: NSRange(location: 0, length: text.length)) else {
            return NSAttributedString(string: note.body, attributes: base)
        }

        // AppKit serializes the system font as Helvetica Neue in portable RTF.
        text.enumerateAttribute(.font, in: NSRange(location: 0, length: text.length)) { value, range, _ in
            guard let font = value as? NSFont, font.familyName == "Helvetica Neue",
                  [body, heading, subheading].contains(where: { $0.pointSize == font.pointSize }) else { return }
            let traits = NSFontManager.shared.traits(of: font)
            let bold = traits.contains(.boldFontMask)
            let weight: NSFont.Weight = bold ? (font.pointSize == subheading.pointSize ? .semibold : .bold) : .regular
            var restored = NSFont.systemFont(ofSize: font.pointSize, weight: weight)
            if traits.contains(.italicFontMask) {
                restored = NSFontManager.shared.convert(restored, toHaveTrait: .italicFontMask)
            }
            text.addAttribute(.font, value: restored, range: range)
        }
        return text
    }
}

private extension NSAttributedString {
    var encodedRTF: Data? {
        guard length > 0 else { return nil }
        let range = NSRange(location: 0, length: length)
        if containsAttachments(in: range) { return rtfd(from: range, documentAttributes: [:]) }
        return rtf(from: range, documentAttributes: [:])
    }
}

@MainActor
private enum InlineImage {
    static func attachment(_ image: NSImage, isSticker: Bool) -> NSTextAttachment? {
        guard let pixels = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        let bitmap = NSBitmapImageRep(cgImage: pixels)
        let width = CGFloat(pixels.width), height = CGFloat(pixels.height)
        let scale = isSticker ? 92 / max(width, height) : min(1, 390 / width, 320 / height)
        // Store the display size in the image resolution. AppKit resets attachment
        // cell bounds when opening RTFD, but keeps this size and the full pixels.
        bitmap.size = NSSize(width: width * scale, height: height * scale)
        let photo = !bitmap.hasAlpha && !isSticker && max(width, height) > 800
        guard let data = bitmap.representation(using: photo ? .jpeg : .png,
                                               properties: photo ? [.compressionFactor: 0.90] : [:]) else { return nil }
        let wrapper = FileWrapper(regularFileWithContents: data)
        wrapper.preferredFilename = "\(isSticker ? "Sticker" : "Image")-\(UUID().uuidString).\(photo ? "jpg" : "png")"
        return NSTextAttachment(fileWrapper: wrapper)
    }
}

/// Prefixes are ordinary Unicode text, so copying, searching and exporting keep the list readable.
private struct ListMarker {
    let action: EditorAction
    let length: Int
    let number: Int

    init?(_ text: NSString, at start: Int) {
        let range = NSRange(location: start, length: min(12, text.length - start))
        let match = text.range(of: #"^(?:[•☐☑│] ?|[0-9]{1,9}\. )"#, options: .regularExpression, range: range)
        guard match.location == start else { return nil }
        let marker = text.substring(with: match)
        length = match.length
        number = Int(marker.dropLast(2)) ?? 0
        switch marker.first {
        case "•": action = .bullet
        case "☐", "☑": action = .checklist
        case "│": action = .quote
        default: action = .numbered
        }
    }
}

fileprivate final class NoteTextView: NSTextView, NSTextViewDelegate {
    weak var controller: EditorController?
    var onChange: ((String, Data?) -> Void)?
    private var noteID: UUID?
    private let history = UndoManager()
    private var toolbarUpdatePending = false
    override var undoManager: UndoManager? { history }

    func display(_ note: FolioNote) {
        let editable = note.trashedAt == nil
        guard note.id != noteID || editable != isEditable else { return }
        onChange = nil
        unmarkText()
        breakUndoCoalescing()
        noteID = note.id
        isEditable = editable
        textStorage?.setAttributedString(Typography.content(for: note))
        setSelectedRange(NSRange(location: 0, length: 0))
        if note.body.isEmpty { typingAttributes = Typography.base }
        history.removeAllActions()
        scrollToBeginningOfDocument(nil)
        needsDisplay = true
        updateToolbar()
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        if string.isEmpty && isEditable {
            NSString(string: "Start writing…").draw(at: textContainerOrigin, withAttributes: [
                .font: Typography.body, .foregroundColor: NSColor.placeholderTextColor
            ])
        }
    }

    func textDidChange(_ notification: Notification) {
        guard let storage = textStorage else { return }
        onChange?(storage.string, storage.encodedRTF)
        updateToolbar()
    }

    func textViewDidChangeSelection(_ notification: Notification) { updateToolbar() }
    func textViewDidChangeTypingAttributes(_ notification: Notification) { updateToolbar() }

    // Loading a note can send selection notifications within SwiftUI's update pass.
    private func updateToolbar() {
        guard !toolbarUpdatePending else { return }
        toolbarUpdatePending = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.toolbarUpdatePending = false
            guard let controller = self.controller, controller.view === self else { return }
            let actions = self.currentActions
            if controller.active != actions { controller.active = actions }
        }
    }

    private var currentActions: Set<EditorAction> {
        let range = selectedRange()
        let attributes = range.length == 0 ? typingAttributes :
            textStorage?.attributes(at: range.location, effectiveRange: nil) ?? Typography.base
        let font = attributes[.font] as? NSFont ?? Typography.body
        let traits = NSFontManager.shared.traits(of: font)
        var actions: Set<EditorAction> = [font.pointSize >= 23 ? .heading : font.pointSize >= 19 ? .subheading : .body]
        if traits.contains(.boldFontMask) { actions.insert(.bold) }
        if traits.contains(.italicFontMask) { actions.insert(.italic) }
        if (attributes[.underlineStyle] as? Int ?? 0) != 0 { actions.insert(.underline) }
        if (attributes[.strikethroughStyle] as? Int ?? 0) != 0 { actions.insert(.strikethrough) }
        let text = string as NSString
        if let marker = ListMarker(text, at: text.paragraphRange(for: range).location) {
            actions.insert(marker.action)
        }
        return actions
    }

    func apply(_ action: EditorAction) {
        guard let storage = textStorage else { return }
        let selection = selectedRange()
        let paragraphs = (string as NSString).paragraphRange(for: selection)
        let range: NSRange
        switch action {
        case .bullet, .numbered, .checklist, .quote:
            formatList(action, range: paragraphs)
            return
        case .body, .heading, .subheading: range = paragraphs
        default: range = selection
        }
        let enabled = !currentActions.contains(action)
        func transform(_ source: Attributes) -> Attributes {
            var result = source
            switch action {
            case .body: result[.font] = Typography.body
            case .heading: result[.font] = Typography.heading
            case .subheading: result[.font] = Typography.subheading
            case .bold, .italic:
                let font = source[.font] as? NSFont ?? Typography.body
                let trait: NSFontTraitMask = action == .bold ? .boldFontMask : .italicFontMask
                result[.font] = enabled ? NSFontManager.shared.convert(font, toHaveTrait: trait)
                    : NSFontManager.shared.convert(font, toNotHaveTrait: trait)
            case .underline, .strikethrough:
                result[action == .underline ? .underlineStyle : .strikethroughStyle] =
                    enabled ? NSUnderlineStyle.single.rawValue : nil
            default: break
            }
            return result
        }
        if range.length == 0 {
            typingAttributes = transform(typingAttributes)
            updateToolbar()
            return
        }
        guard shouldChangeText(in: range, replacementString: nil) else { return }
        storage.beginEditing()
        storage.enumerateAttributes(in: range) { attributes, run, _ in
            storage.setAttributes(transform(attributes), range: run)
        }
        storage.endEditing()
        if selection.length == 0 { typingAttributes = transform(typingAttributes) }
        didChangeText()
    }

    private func replace(_ range: NSRange, with content: NSAttributedString,
                         selecting selection: NSRange, scrollToSelection: Bool = true) {
        guard let storage = textStorage, shouldChangeText(in: range, replacementString: content.string) else { return }
        storage.replaceCharacters(in: range, with: content)
        setSelectedRange(selection)
        didChangeText()
        if scrollToSelection { scrollRangeToVisible(selection) }
    }

    func insertImages(_ images: [NSImage], isSticker: Bool = false) -> Bool {
        guard isEditable, !images.isEmpty else { return false }
        let content = NSMutableAttributedString()
        for image in images {
            guard let attachment = InlineImage.attachment(image, isSticker: isSticker) else { return false }
            content.append(NSAttributedString(attachment: attachment))
        }
        content.addAttributes(Typography.base, range: NSRange(location: 0, length: content.length))
        let range = selectedRange()
        let caret = NSRange(location: range.location + content.length, length: 0)
        let previousAttributes = typingAttributes
        breakUndoCoalescing()
        replace(range, with: content, selecting: caret)
        typingAttributes = previousAttributes.filter { $0.key != .attachment }
        return true
    }

    // Native paste and drag both pass through this hook. Keep mixed text and
    // attachments on AppKit's rich path, including copy/paste between notes.
    override func readSelection(from board: NSPasteboard, type: NSPasteboard.PasteboardType) -> Bool {
        guard isEditable else { return false }
        if board.availableType(from: [.rtfd]) != nil {
            return super.readSelection(from: board, type: type)
        }
        if board.availableType(from: [.fileURL]) != nil {
            let options: [NSPasteboard.ReadingOptionKey: Any] = [.urlReadingFileURLsOnly: true]
            guard let urls = board.readObjects(forClasses: [NSURL.self], options: options) as? [URL] else { return false }
            var images: [NSImage] = []
            for url in urls {
                guard UTType(filenameExtension: url.pathExtension)?.conforms(to: .image) == true,
                      let image = FolioImage.load(url) else { return false }
                images.append(image)
            }
            return insertImages(images)
        }
        if let format = board.availableType(from: [.png, .tiff]),
           let data = board.data(forType: format), let source = NSImage(data: data),
           let image = FolioImage.normalized(source) {
            return insertImages([image])
        }
        return super.readSelection(from: board, type: type)
    }

    private func formatList(_ action: EditorAction, range: NSRange) {
        guard let storage = textStorage else { return }
        let text = string as NSString
        let replacement = NSMutableAttributedString(attributedString: storage.attributedSubstring(from: range))
        let remove = currentActions.contains(action)
        var start = range.location
        var delta = 0
        var number = 1
        let selection = selectedRange()
        var caret = selection.location
        repeat {
            let previous = ListMarker(text, at: start)
            let oldLength = previous?.length ?? 0
            let prefix = remove ? "" : action.marker(number: number)
            let marker = Typography.prefix(prefix)
            if !remove || previous?.action == action {
                let target = NSRange(location: start - range.location + delta, length: oldLength)
                replacement.replaceCharacters(in: target, with: marker)
                delta += marker.length - oldLength
                if start == range.location { caret = max(start + marker.length, caret + delta) }
            }
            start = NSMaxRange(text.paragraphRange(for: NSRange(location: start, length: 0)))
            number += 1
        } while start < NSMaxRange(range)
        let result = selection.length == 0 ? NSRange(location: caret, length: 0) :
            NSRange(location: range.location, length: replacement.length)
        replace(range, with: replacement, selecting: result)
    }

    override func insertNewline(_ sender: Any?) {
        let text = string as NSString
        let selection = selectedRange()
        let line = text.paragraphRange(for: selection)
        guard isEditable, selection.length == 0, !hasMarkedText() else { return super.insertNewline(sender) }
        guard let marker = ListMarker(text, at: line.location),
              selection.location >= line.location + marker.length else {
            let isHeading = (typingAttributes[.font] as? NSFont)?.pointSize ?? 0 >= 19
            super.insertNewline(sender)
            if isHeading { typingAttributes = Typography.base }
            return
        }
        let content = text.substring(with: line).dropFirst(marker.length)
        if content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let prefix = NSRange(location: line.location, length: marker.length)
            replace(prefix, with: NSAttributedString(), selecting: NSRange(location: line.location, length: 0))
        } else {
            let addition = Typography.prefix(marker.action.marker(number: marker.number + 1), newline: true)
            let caret = NSRange(location: selection.location + addition.length, length: 0)
            replace(selection, with: addition, selecting: caret)
        }
    }

    override func mouseDown(with event: NSEvent) {
        if isEditable, event.clickCount == 1, let layout = layoutManager, let container = textContainer {
            let local = convert(event.locationInWindow, from: nil)
            let point = NSPoint(x: local.x - textContainerOrigin.x, y: local.y - textContainerOrigin.y)
            let glyph = layout.glyphIndex(for: point, in: container)
            if glyph < layout.numberOfGlyphs,
               layout.boundingRect(forGlyphRange: NSRange(location: glyph, length: 1), in: container).contains(point) {
                let index = layout.characterIndexForGlyph(at: glyph)
                let source = string as NSString
                if ListMarker(source, at: index)?.action == .checklist, let storage = textStorage {
                    let range = NSRange(location: index, length: 1)
                    let symbol = source.substring(with: range) == "☐" ? "☑" : "☐"
                    let attributes = storage.attributes(at: index, effectiveRange: nil)
                    let replacement = NSAttributedString(string: symbol, attributes: attributes)
                    replace(range, with: replacement, selecting: selectedRange(), scrollToSelection: false)
                    return
                }
            }
        }
        super.mouseDown(with: event)
    }
}
