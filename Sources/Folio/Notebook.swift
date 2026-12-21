import AppKit
import SwiftUI
import FolioCore
import UniformTypeIdentifiers

enum FocusTarget { case search, title }

struct FolderPrompt: Identifiable {
    let folder: FolioFolder?
    let id = UUID()
}

enum Removal: Identifiable {
    case folder(FolioFolder)
    case note(FolioNote)
    case trash
    var id: String {
        switch self {
        case .folder(let folder): return folder.id.uuidString
        case .note(let note): return note.id.uuidString
        case .trash: return "trash"
        }
    }
}

@MainActor
final class Notebook: ObservableObject {
    @Published private(set) var library = FolioLibrary()
    @Published private(set) var selection: UUID?
    @Published private(set) var filter = CollectionFilter.all
    @Published private(set) var search = ""
    @Published var order: NoteOrder = NoteOrder(rawValue: UserDefaults.standard.string(forKey: "sort") ?? "") ?? .edited {
        didSet { UserDefaults.standard.set(order.rawValue, forKey: "sort") }
    }
    @Published var focusMode = false
    @Published var requestedFocus: FocusTarget?
    @Published var folderPrompt: FolderPrompt?
    @Published var removal: Removal?
    @Published var notice: String?
    @Published var loadFailure: String?
    @Published private(set) var saveFailure: String?
    @Published private(set) var needsSave = false
    @Published private(set) var importingPDF = false
    let editor = EditorController()
    private let store: LibraryStore
    private let writer = DispatchQueue(label: "Folio.LibraryWriter", qos: .utility)
    private var revision = 0
    private var pending: Task<Void, Never>?

    init(directory: URL = Notebook.defaultDirectory) {
        store = LibraryStore(directory: directory)
        reload()
    }

    nonisolated static var defaultDirectory: URL {
        URL.applicationSupportDirectory.appending(path: "Folio", directoryHint: .isDirectory)
    }

    func reload() {
        do {
            var recovered = false
            if let loaded = try store.load(onRecovery: { recovered = true }) {
                library = loaded
            } else {
                library = Self.starterLibrary()
                changed()
            }
            loadFailure = nil
            let last = UserDefaults.standard.string(forKey: "selectedNote").flatMap(UUID.init(uuidString:))
            selection = results.first(where: { $0.id == last })?.id ?? results.first?.id
            if recovered { notice = "Folio recovered your notes from its last backup. Recent edits may be missing." }
        } catch {
            loadFailure = error.localizedDescription
        }
    }

    var selected: FolioNote? { library.notes.first { $0.id == selection } }
    var results: [FolioNote] { order.sortedNotes(in: library, filter: filter, query: search) }
    var collectionTitle: String {
        switch filter {
        case .all: return "All Notes"
        case .favorites: return "Favorites"
        case .trash: return "Trash"
        case .folder(let id): return folderName(id) ?? "Notes"
        }
    }

    func folderName(_ id: UUID?) -> String? { library.folders.first { $0.id == id }?.name }

    func select(_ id: UUID?) {
        if selection != id { NSApp.keyWindow?.makeFirstResponder(nil) }
        selection = id
        if let id, filter != .trash { UserDefaults.standard.set(id.uuidString, forKey: "selectedNote") }
        if id == nil { focusMode = false }
    }

    func show(_ newFilter: CollectionFilter) {
        filter = newFilter
        search = ""
        select(results.first?.id)
    }

    func searchFor(_ text: String) {
        search = text
        let matches = results
        if !matches.contains(where: { $0.id == selection }) {
            // Let the search field retain keyboard focus while its results change.
            selection = matches.first?.id
        }
    }

    func focus(_ target: FocusTarget) {
        if target == .search { focusMode = false }
        requestedFocus = target
    }

    func newNote() {
        guard loadFailure == nil, !importingPDF else { return }
        addNote(FolioNote())
        focus(.title)
    }

    private func addNote(_ newNote: FolioNote) {
        if filter == .trash { filter = .all }
        search = ""
        var note = newNote
        if case let .folder(id) = filter { note.folderID = id }
        note.isFavorite = filter == .favorites
        library.notes.insert(note, at: 0)
        select(note.id)
        changed()
    }

    func pdfURL(for documentID: UUID) -> URL { store.pdfURL(for: documentID) }

    func choosePDF(into session: DrawingSession? = nil) {
        guard loadFailure == nil, !importingPDF else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.pdf]
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.title = "Import PDF"
        panel.message = session == nil
            ? "Create a new note with a drawing page for each PDF page."
            : "Insert all PDF pages here. You can undo the import in one step."
        panel.prompt = "Import"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        importPDF(from: url, into: session)
    }

    func importPDF(from url: URL, into session: DrawingSession? = nil) {
        guard loadFailure == nil, !importingPDF else { return }
        if session != nil && (selected == nil || selected?.trashedAt != nil) { return }
        CanvasTextEditor.finishActive()
        let target = session == nil ? nil : selection
        importingPDF = true
        Task { [store] in
            defer { importingPDF = false }
            do {
                let pages = try await Task.detached(priority: .userInitiated) {
                    try store.importPDF(from: url)
                }.value
                if let session, let target {
                    // The drawing owns its undo history. Never insert pages into a different note.
                    guard selection == target, selected?.trashedAt == nil else {
                        notice = "The open note changed. Reopen the drawing and import the PDF again."
                        return
                    }
                    session.insertPDF(pages)
                } else {
                    var note = FolioNote(title: url.deletingPathExtension().lastPathComponent)
                    note.drawingPages = pages
                    requestedFocus = nil
                    addNote(note)
                }
            } catch {
                notice = "Couldn’t import “" + url.lastPathComponent + "”. " + error.localizedDescription
            }
        }
    }

    func duplicate(_ original: FolioNote) {
        var copy = FolioNote(title: original.displayTitle + " copy", body: original.body,
                             rtf: original.rtf, folderID: original.folderID)
        copy.isFavorite = original.isFavorite
        copy.drawingPages = original.drawingPages
        search = ""
        library.notes.insert(copy, at: 0)
        select(copy.id)
        changed()
        focus(.title)
    }

    func changeTitle(_ title: String, id: UUID) {
        update(id) { note in
            note.title = title
            note.modifiedAt = Date()
        }
    }

    func changeBody(_ text: String, rtf: Data?, id: UUID) {
        update(id) { note in
            note.body = text
            note.rtf = rtf
            note.modifiedAt = Date()
        }
    }

    func changeDrawing(_ pages: [InkPage], id: UUID) {
        guard let note = library.notes.first(where: { $0.id == id }), note.trashedAt == nil else { return }
        let next = pages.isEmpty ? nil : pages
        guard next != note.drawingPages else { return }
        update(id) { note in
            note.drawingPages = next
            note.modifiedAt = Date()
        }
    }

    private func update(_ id: UUID, _ edit: (inout FolioNote) -> Void) {
        guard let index = library.notes.firstIndex(where: { $0.id == id }) else { return }
        edit(&library.notes[index])
        changed()
    }

    func favorite(_ id: UUID) {
        update(id) { $0.isFavorite.toggle() }
        reconcileSelection()
    }

    func pin(_ id: UUID) { update(id) { $0.isPinned.toggle() } }

    func move(_ id: UUID, to folderID: UUID?) {
        update(id) { $0.folderID = folderID }
        reconcileSelection()
    }

    func trash(_ id: UUID) {
        CanvasTextEditor.finishActive()
        let next = results.firstIndex { $0.id == id } ?? 0
        update(id) { $0.trashedAt = Date() }
        reconcileSelection(preferredIndex: next)
    }

    func restore(_ id: UUID) {
        update(id) { $0.trashedAt = nil }
        reconcileSelection()
    }

    private func reconcileSelection(preferredIndex: Int = 0) {
        let matches = results
        if !matches.contains(where: { $0.id == selection }) {
            select(matches.isEmpty ? nil : matches[min(preferredIndex, matches.count - 1)].id)
        }
    }

    func saveFolder(_ existing: FolioFolder?, name: String) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        if let existing, let index = library.folders.firstIndex(where: { $0.id == existing.id }) {
            library.folders[index].name = name
        } else {
            let folder = FolioFolder(name: name)
            library.folders.append(folder)
            show(.folder(folder.id))
        }
        folderPrompt = nil
        changed()
    }

    func remove(_ item: Removal) {
        switch item {
        case .folder(let folder):
            library.folders.removeAll { $0.id == folder.id }
            for i in library.notes.indices where library.notes[i].folderID == folder.id {
                library.notes[i].folderID = nil
            }
            if filter == .folder(folder.id) { show(.all) }
        case .note(let note):
            library.notes.removeAll { $0.id == note.id && $0.trashedAt != nil }
        case .trash:
            library.notes.removeAll { $0.trashedAt != nil }
        }
        changed()
        reconcileSelection()
    }

    func export(_ source: FolioNote, as type: UTType) {
        CanvasTextEditor.finishActive()
        let note = library.notes.first(where: { $0.id == source.id }) ?? source
        let format: UTType = type == .rtf && EditorController.hasImages(note) ? .rtfd : type
        let panel = NSSavePanel()
        panel.allowedContentTypes = [format]
        let annotated = format == .pdf && note.drawingPages?.contains(where: { $0.pdf != nil }) == true
        panel.nameFieldStringValue = (String(note.displayTitle.prefix(120)) + (annotated ? " – Annotated" : ""))
            .replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let data: Data
            if format == .pdf {
                data = try InkRenderer.pdf(note.drawingPages ?? [], pdfURL: store.pdfURL(for:))
            } else if format == .rtf || format == .rtfd {
                let rich = NSMutableAttributedString()
                if !note.title.isEmpty {
                    rich.append(NSAttributedString(string: note.title + "\n\n", attributes: [.font: NSFont.boldSystemFont(ofSize: 24)]))
                }
                rich.append(EditorController.richText(for: note))
                let documentType: NSAttributedString.DocumentType = format == .rtfd ? .rtfd : .rtf
                let file = try rich.fileWrapper(from: NSRange(location: 0, length: rich.length),
                                                documentAttributes: [.documentType: documentType])
                try file.write(to: url, options: .atomic, originalContentsURL: nil)
                return
            } else {
                data = Data(note.plainText.replacingOccurrences(of: "\u{FFFC}", with: "").utf8)
            }
            try data.write(to: url, options: .atomic)
        } catch {
            notice = "The note couldn’t be exported. " + error.localizedDescription
        }
    }

    private func changed() {
        revision += 1
        if !needsSave { needsSave = true }
        pending?.cancel()
        pending = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(350)) } catch { return }
            self?.writeInBackground()
        }
    }

    private func writeInBackground() {
        let version = revision
        writer.async { [weak self, library, store] in
            let result = Result { try store.save(library) }
            DispatchQueue.main.async { [weak self] in
                guard let self, version == self.revision else { return }
                self.didSave(result)
            }
        }
    }

    @discardableResult func flush() -> Bool {
        guard needsSave, loadFailure == nil else { return true }
        pending?.cancel()
        revision += 1
        didSave(writer.sync { Result { try store.save(library) } })
        return !needsSave
    }

    private func didSave(_ result: Result<Void, Error>) {
        switch result {
        case .success:
            needsSave = false
            saveFailure = nil
        case .failure(let error):
            saveFailure = error.localizedDescription
        }
    }
}
