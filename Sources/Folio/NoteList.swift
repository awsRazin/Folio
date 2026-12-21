import SwiftUI
import FolioCore

struct NoteList: View {
    @EnvironmentObject private var book: Notebook
    let focus: FocusState<FocusTarget?>.Binding

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 5) {
                Text(book.collectionTitle)
                    .font(.system(size: 23, weight: .semibold)).tracking(-0.6).lineLimit(1)
                    .help(book.collectionTitle)
                Spacer(minLength: 4)
                if book.filter == .trash {
                    Button("Empty…") { book.removal = .trash }
                        .disabled(!book.library.notes.contains(where: { $0.trashedAt != nil }))
                        .buttonStyle(.plain).foregroundStyle(Color.clay)
                } else {
                    Menu {
                        Picker("Sort by", selection: $book.order) {
                            ForEach(NoteOrder.allCases, id: \.self) { order in
                                Text(order.rawValue).tag(order)
                            }
                        }.pickerStyle(.inline)
                    } label: {
                        ToolIcon(symbol: "arrow.up.arrow.down", size: 14)
                    }.iconMenu("Sort Notes")
                }
            }
            .padding(.leading, 21).padding(.trailing, 13)
            .frame(height: 38).padding(.top, 40)

            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").font(.system(size: 14))
                TextField("Search notes", text: Binding(get: { book.search }, set: book.searchFor))
                    .textFieldStyle(.plain)
                    .focused(focus, equals: .search)
                    .font(.system(size: 14)).foregroundStyle(Color.ink)
                    .onSubmit { DispatchQueue.main.async { book.editor.focus() } }
                    .onExitCommand { book.searchFor(""); focus.wrappedValue = nil }
                if book.search.isEmpty {
                    Text("⌘F").font(.system(size: 12))
                } else {
                    Button { book.searchFor("") } label: {
                        Image(systemName: "xmark.circle.fill")
                    }.buttonStyle(.plain).help("Clear Search")
                }
            }
            .foregroundStyle(Color.faint)
            .padding(.horizontal, 11).frame(height: 37)
            .background(Color(0xF1EFEA, 0x343331), in: RoundedRectangle(cornerRadius: 9))
            .overlay {
                if focus.wrappedValue == .search {
                    RoundedRectangle(cornerRadius: 9).stroke(Color.clay.opacity(0.7), lineWidth: 1.5)
                }
            }
            .padding(.horizontal, 16).padding(.top, 18).padding(.bottom, 12)

            let notes = book.results
            if notes.isEmpty {
                Text(book.search.isEmpty ? "No notes" : "No matching notes")
                    .foregroundStyle(Color.quiet)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 28)
                Spacer()
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 6) {
                            if book.filter == .trash {
                                section("Deleted", notes)
                            } else {
                                section("Pinned", notes.filter(\.isPinned), icon: "pin.fill")
                                section(book.search.isEmpty ? "Notes" : "Results", notes.filter { !$0.isPinned })
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.bottom, 18)
                    }
                    .onChange(of: book.selection, initial: true) { _, id in
                        if let id { proxy.scrollTo(id) }
                    }
                    .onChange(of: book.order) {
                        if let id = book.selection { proxy.scrollTo(id) }
                    }
                }
            }
        }
        .background(Color.column)
    }

    @ViewBuilder private func section(_ title: String, _ notes: [FolioNote], icon: String? = nil) -> some View {
        if !notes.isEmpty {
            HStack(spacing: 5) {
                if let icon {
                    Image(systemName: icon).font(.system(size: 10)).rotationEffect(.degrees(32))
                        .foregroundStyle(Color.faint)
                }
                Caption(title)
            }.padding(.leading, 9).padding(.top, 13).padding(.bottom, 3)
            ForEach(notes) { note in
                NoteRow(note: note).id(note.id)
            }
        }
    }
}

private struct NoteRow: View {
    @EnvironmentObject private var book: Notebook
    let note: FolioNote

    private var preview: String {
        var body = note.body[...]
        if note.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            body = body.drop(while: { $0 == "\n" })
            body = body.drop(while: { $0 != "\n" })
        }
        let lines = body.prefix(220).split(separator: "\n", omittingEmptySubsequences: false)
        let paragraph = lines.drop(while: { $0.isEmpty }).prefix(while: { !$0.isEmpty })
        let text = paragraph.joined(separator: " ").replacingOccurrences(of: "\u{FFFC}", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty { return text }
        if EditorController.hasImages(note) { return "Image attachment" }
        if let pages = note.drawingPages, pages.contains(where: { $0.pdf != nil }) {
            return "PDF · " + String(pages.count) + (pages.count == 1 ? " page" : " pages")
        }
        return note.drawingPages == nil ? "No additional text" : "Handwritten note"
    }

    private var date: String {
        let date = note.trashedAt ?? (book.order == .created ? note.createdAt : note.modifiedAt)
        if Calendar.current.isDateInToday(date) { return date.formatted(date: .omitted, time: .shortened) }
        if Calendar.current.isDateInYesterday(date) { return "Yesterday" }
        return date.formatted(.dateTime.month(.abbreviated).day())
    }

    var body: some View {
        let selected = book.selection == note.id
        Button {
            book.select(note.id)
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 4) {
                    Text(note.displayTitle)
                        .font(.system(size: 15, weight: .semibold))
                        .lineLimit(1)
                    Spacer(minLength: 3)
                    if EditorController.hasImages(note) {
                        Image(systemName: "photo").foregroundStyle(Color.clay).font(.system(size: 12))
                            .accessibilityLabel("Contains images")
                    }
                    if note.drawingPages?.contains(where: { $0.pdf != nil }) == true {
                        Image(systemName: "doc.richtext").foregroundStyle(Color.clay).font(.system(size: 12))
                            .accessibilityLabel("Contains PDF")
                    } else if note.drawingPages != nil {
                        Image(systemName: "pencil.tip").foregroundStyle(Color.clay).font(.system(size: 12))
                            .accessibilityLabel("Contains handwriting")
                    }
                    if note.isFavorite {
                        Image(systemName: "star.fill").foregroundStyle(Color.clay).font(.system(size: 11))
                            .accessibilityLabel("Favorite")
                    }
                }
                Text(preview)
                    .font(.system(size: 13.5))
                    .lineSpacing(2).lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .foregroundStyle(Color.quiet)
                HStack(spacing: 5) {
                    if let name = book.folderName(note.folderID) {
                        Image(systemName: "folder").font(.system(size: 11))
                        Text(name).lineLimit(1)
                    }
                    Spacer(minLength: 6)
                    Text(date)
                }
                .font(.system(size: 11.5, weight: .regular))
                .foregroundStyle(selected ? Color.clay : Color.faint)
                .padding(.top, 4)
            }
            .padding(.horizontal, 13).padding(.vertical, 12)
            .modifier(HoverSurface(fill: selected ? .selectedPage : .clear, radius: 10))
            .overlay {
                if selected {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(Color.clay.opacity(0.21), lineWidth: 1)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .contextMenu { NoteActions(note: note) }
        .draggable("folio-note:" + note.id.uuidString)
    }
}

struct MoveActions: View {
    @EnvironmentObject private var book: Notebook
    let note: FolioNote
    var body: some View {
        Button {
            book.move(note.id, to: nil)
        } label: {
            Label("No Folder", systemImage: note.folderID == nil ? "checkmark" : "tray")
        }
        Divider()
        ForEach(book.library.folders) { folder in
            Button {
                book.move(note.id, to: folder.id)
            } label: {
                Label(folder.name, systemImage: folder.id == note.folderID ? "checkmark" : "folder")
            }
        }
    }
}

struct NoteActions: View {
    @EnvironmentObject private var book: Notebook
    let note: FolioNote
    var body: some View {
        if note.trashedAt == nil {
            Button(note.isPinned ? "Unpin Note" : "Pin Note", systemImage: note.isPinned ? "pin.slash" : "pin") {
                book.pin(note.id)
            }
            Button(note.isFavorite ? "Remove from Favorites" : "Add to Favorites", systemImage: "star") {
                book.favorite(note.id)
            }
            Menu("Move to", systemImage: "folder") { MoveActions(note: note) }
            Divider()
            Button("Duplicate", systemImage: "plus.square.on.square") { book.duplicate(note) }
            Button("Copy as Text", systemImage: "doc.on.doc") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(note.plainText, forType: .string)
            }
            Menu("Export", systemImage: "square.and.arrow.up") {
                if note.drawingPages != nil {
                    Button("Drawings (.pdf)…") { book.export(note, as: .pdf) }
                }
                Button(EditorController.hasImages(note) ? "Rich Text with Images (.rtfd)…" : "Rich Text (.rtf)…") {
                    book.export(note, as: .rtf)
                }
                Button("Plain Text (.txt)…") { book.export(note, as: .plainText) }
            }
            Divider()
            Button("Move to Trash", systemImage: "trash", role: .destructive) { book.trash(note.id) }
        } else {
            Button("Restore Note", systemImage: "arrow.uturn.backward") { book.restore(note.id) }
            Button("Delete Permanently…", systemImage: "trash", role: .destructive) { book.removal = .note(note) }
        }
    }
}
