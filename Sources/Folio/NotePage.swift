import SwiftUI
import FolioCore

struct NotePage: View {
    @EnvironmentObject private var book: Notebook
    let note: FolioNote
    let focus: FocusState<FocusTarget?>.Binding
    let compact: Bool
    @State private var drawingModes: [UUID: Bool] = [:]
    private var drawing: Bool {
        drawingModes[note.id] ?? (note.drawingPages != nil && note.body.isEmpty)
    }

    var body: some View {
        VStack(spacing: 0) {
            navigationBar
                .padding(.horizontal, compact ? 18 : 28)
                .frame(height: 38).padding(.top, 40)
            if drawing {
                VStack(alignment: .leading, spacing: 12) {
                    title
                    DrawingDesk(note: note) { [id = note.id] pages in
                        drawingModes[id] = true
                        book.changeDrawing(pages, id: id)
                    }.id(note.id)
                }
                .padding(.horizontal, compact ? 18 : 28)
                .padding(.top, 8)
            } else {
                textPage
            }
            status
        }
    }

    private var textPage: some View {
        VStack(alignment: .leading, spacing: 0) {
            title
            HStack(spacing: 7) {
                Image(systemName: "calendar").font(.system(size: 12))
                Text((note.trashedAt ?? note.modifiedAt).formatted(date: .long, time: .omitted))
                Text("·")
                Text((note.trashedAt ?? note.modifiedAt).formatted(date: .omitted, time: .shortened))
            }
            .font(.system(size: 12.5))
            .foregroundStyle(Color.faint)
            .help("Created " + note.createdAt.formatted(date: .long, time: .shortened))
            .padding(.top, 8)
            .padding(.bottom, 21)
            if note.trashedAt == nil {
                FormatBar(controller: book.editor)
            } else {
                HStack {
                    Text("This note is in Trash.")
                    Spacer()
                    Button("Restore") { book.restore(note.id) }
                }.padding(10).background(.quaternary, in: RoundedRectangle(cornerRadius: 8))
            }
            RichEditor(note: note, controller: book.editor) { text, rtf in
                book.changeBody(text, rtf: rtf, id: note.id)
            }
            .accessibilityLabel("Note body")
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.top, 18)
        }
        .padding(.top, 23)
        .frame(maxWidth: 760)
        .padding(.horizontal, book.focusMode ? 60 : compact ? 27 : 48)
        .frame(maxWidth: .infinity)
    }

    private var title: some View {
        TextField("Untitled", text: Binding(get: { note.title }, set: { book.changeTitle($0, id: note.id) }))
            .id(note.id)
            .textFieldStyle(.plain)
            .font(.system(size: drawing ? 24 : compact ? 32 : 37, weight: .semibold, design: .serif))
            .lineLimit(1)
            .accessibilityLabel("Note title")
            .focused(focus, equals: .title)
            .disabled(note.trashedAt != nil)
            .onSubmit {
                if drawing { focus.wrappedValue = nil }
                else { DispatchQueue.main.async { book.editor.focus() } }
            }
    }

    @ViewBuilder private var navigationBar: some View {
        HStack(spacing: 5) {
            if note.trashedAt == nil {
                Menu {
                    MoveActions(note: note)
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: note.folderID == nil ? "tray" : "folder").font(.system(size: 14))
                        Text(book.folderName(note.folderID) ?? "All Notes")
                            .lineLimit(1).truncationMode(.tail).frame(maxWidth: compact ? 88 : 155)
                        Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
                    }
                    .foregroundStyle(Color.quiet)
                    .padding(.horizontal, 7).frame(height: 29)
                    .modifier(HoverSurface())
                }.iconMenu("Move to Folder")
            } else {
                Label("Trash", systemImage: "trash").foregroundStyle(Color.quiet)
            }
            Spacer(minLength: 6)
            if note.trashedAt == nil || note.drawingPages != nil {
                Button {
                    NSApp.keyWindow?.makeFirstResponder(nil)
                    drawingModes[note.id] = !drawing
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: drawing ? "text.alignleft" : "pencil.tip")
                        Text(drawing ? "Text" : "Draw")
                        if !drawing && note.drawingPages != nil {
                            Circle().frame(width: 5, height: 5)
                        }
                    }
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color.clay)
                    .padding(.horizontal, 9).frame(height: 29)
                    .modifier(HoverSurface(fill: .softClay))
                }
                .buttonStyle(.plain)
                .keyboardShortcut("k", modifiers: [.shift, .command])
                .help(drawing ? "Show Typed Note (⇧⌘K)" : "Draw and Handwrite (⇧⌘K)")
            }
            if note.trashedAt == nil {
                ToolButton(note.isPinned ? "pin.fill" : "pin", note.isPinned ? "Unpin Note" : "Pin Note",
                           selected: note.isPinned) { book.pin(note.id) }
                ToolButton(note.isFavorite ? "star.fill" : "star",
                           note.isFavorite ? "Remove from Favorites" : "Add to Favorites",
                           selected: note.isFavorite) { book.favorite(note.id) }
            }
            Menu {
                NoteActions(note: note)
            } label: {
                ToolIcon(symbol: "ellipsis.circle", size: 17)
            }.iconMenu("Note Options")
            Rule(vertical: true).frame(height: 18).padding(.horizontal, 6)
            ToolButton(book.focusMode ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right",
                       book.focusMode ? "Exit Focus Mode (⇧⌘F)" : "Focus Mode (⇧⌘F)", size: 14) {
                book.focusMode.toggle()
            }
        }
    }

    private var status: some View {
        let text = note.body.replacingOccurrences(of: "\u{FFFC}", with: " ")
        let count = text.split(whereSeparator: \.isWhitespace).count
        let characters = note.body.count - note.body.utf16.lazy.filter { $0 == 0xFFFC }.count
        return HStack(spacing: 6) {
            Image(systemName: book.needsSave ? "clock" : "checkmark.circle")
            Text(book.needsSave ? "Saving…" : "Saved on this Mac")
            Spacer()
            if !drawing {
                Text("\(count) " + (count == 1 ? "word" : "words"))
                Text("·")
                Text("\(characters) " + (characters == 1 ? "character" : "characters"))
            }
        }
        .font(.system(size: 11.5)).foregroundStyle(Color.faint)
        .padding(.horizontal, 25).frame(height: 42)
    }
}

struct ShapePicker: View {
    let onPick: (PageShape) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Shapes").font(.headline).foregroundStyle(Color.ink).padding(.leading, 4)
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(82), spacing: 6), count: 3), spacing: 5) {
                ForEach(PageShape.allCases, id: \.self) { shape in
                    Button { onPick(shape) } label: {
                        VStack(spacing: 6) {
                            Image(systemName: shape.symbol).font(.system(size: 21))
                                .foregroundStyle(Color.clay).frame(height: 24)
                            Text(shape.rawValue.capitalized).font(.system(size: 11.5))
                                .foregroundStyle(Color.ink)
                        }
                        .frame(width: 82, height: 62)
                        .modifier(HoverSurface(radius: 10))
                    }
                    .buttonStyle(.plain).accessibilityLabel(shape.rawValue.capitalized)
                }
            }
        }
        .padding(16).frame(width: 290)
        .background(Color.column)
    }
}

private struct FormatBar: View {
    @EnvironmentObject private var book: Notebook
    @ObservedObject var controller: EditorController
    @State private var stickers = false
    @State private var shapes = false

    var body: some View {
        HStack(spacing: 2) {
            ViewThatFits(in: .horizontal) {
                formatting(compact: false)
                formatting(compact: true)
            }
            Spacer(minLength: 0)
            separator
            ToolButton("photo", "Insert Image…") {
                FolioImage.choose { image in
                    controller.insertImage(image)
                } error: { book.notice = $0 }
            }
            ToolButton("face.smiling", "Insert Sticker", selected: stickers) { stickers.toggle() }
                .popover(isPresented: $stickers) {
                    StickerPicker { sticker in
                        stickers = false
                        insertArtwork(size: CGSize(width: 104, height: 104)) { context, rect in
                            sticker.draw(in: context, rect: rect.insetBy(dx: 4, dy: 4))
                        }
                    }
                }
            ToolButton("square.on.circle", "Insert Shape", selected: shapes) { shapes.toggle() }
                .popover(isPresented: $shapes) {
                    ShapePicker { shape in
                        shapes = false
                        insertShape(shape)
                    }
                }
        }
        .padding(.horizontal, 6)
        .frame(height: 40)
        .background(Color(0xF6F4EF, 0x302F2D), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
    }

    private func insertArtwork(size: CGSize, drawing: (CGContext, CGRect) -> Void) {
        guard let image = FolioImage.artwork(size: size, draw: drawing) else {
            book.notice = "Folio couldn’t create this image."
            return
        }
        controller.insertImage(image, isSticker: true)
    }

    private func insertShape(_ shape: PageShape) {
        let size = CGSize(width: shape.defaultSize.width + 16, height: max(28, shape.defaultSize.height) + 16)
        insertArtwork(size: size) { context, rect in
            let frame = CGRect(x: 8, y: (rect.height - shape.defaultSize.height) / 2,
                               width: shape.defaultSize.width, height: shape.defaultSize.height)
            let object = PageObject(.shape(shape), frame: frame, color: 0xCF603E, width: 6, filled: true)
            PageRenderer().paint(object, in: context)
        }
    }

    private func formatting(compact: Bool) -> some View {
        let width: CGFloat = compact ? 26 : 30
        return HStack(spacing: compact ? 0 : 2) {
            Menu {
                Button("Heading") { controller.perform(.heading) }
                Button("Subheading") { controller.perform(.subheading) }
                Button("Body") { controller.perform(.body) }
            } label: {
                HStack(spacing: 7) {
                    if compact {
                        Image(systemName: "textformat").font(.system(size: 14, weight: .medium))
                    } else {
                        Text(controller.active.contains(.heading) ? "Heading" :
                                controller.active.contains(.subheading) ? "Subheading" : "Body")
                            .font(.system(size: 13, weight: .medium))
                    }
                    Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
                }
                .foregroundStyle(Color.quiet)
                .padding(.horizontal, 7).frame(height: 29)
                .modifier(HoverSurface())
            }.iconMenu("Paragraph Style")
            separator
            tool(.bold, "bold", "Bold (⌘B)", width)
            tool(.italic, "italic", "Italic (⌘I)", width)
            tool(.underline, "underline", "Underline (⌘U)", width)
            tool(.strikethrough, "strikethrough", "Strikethrough (⇧⌘X)", width)
            separator
            tool(.bullet, "list.bullet", "Bulleted List", width)
            tool(.numbered, "list.number", "Numbered List", width)
            tool(.checklist, "checklist", "Checklist (⇧⌘L)", width)
            separator
            tool(.quote, "text.quote", "Quote", width)
        }
        .fixedSize()
    }

    private var separator: some View {
        Color.faint.opacity(0.25).frame(width: 1, height: 16).padding(.horizontal, 5)
    }

    private func tool(_ action: EditorAction, _ icon: String, _ label: String, _ width: CGFloat) -> some View {
        ToolButton(icon, label, selected: controller.active.contains(action), size: 14, width: width) {
            controller.perform(action)
        }
    }
}

struct NoSelection: View {
    @EnvironmentObject private var book: Notebook
    var body: some View {
        VStack(spacing: 13) {
            Image(systemName: !book.search.isEmpty ? "magnifyingglass" : book.filter == .trash ? "trash" : "square.and.pencil")
                .font(.system(size: 36, weight: .light)).foregroundStyle(Color.clay)
            Text(emptyTitle).font(.system(size: 25, weight: .medium, design: .serif))
            if !book.search.isEmpty {
                Button("Clear Search") { book.searchFor("") }.buttonStyle(TerracottaButton())
            } else if book.filter != .trash {
                Button("New Note", action: book.newNote).buttonStyle(TerracottaButton())
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var emptyTitle: String {
        if !book.search.isEmpty { return "No matching notes" }
        switch book.filter {
        case .all: return "Write your first note"
        case .folder: return "This folder is empty"
        case .favorites: return "No favorites yet"
        case .trash: return "Trash is empty"
        }
    }
}
