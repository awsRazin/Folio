import SwiftUI
import FolioCore

@main @MainActor
struct FolioApp: App {
    @NSApplicationDelegateAdaptor(FolioDelegate.self) private var delegate
    @StateObject private var book = FolioDelegate.book
    @AppStorage("theme") private var theme = Theme.system

    var body: some Scene {
        Window("Folio", id: "notebook") {
            Workspace()
                .environmentObject(book)
                .preferredColorScheme(theme.scheme)
                .tint(Color.clay)
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.willResignActiveNotification)) { _ in
                    book.flush()
                }
        }
        .defaultSize(width: 1170, height: 760)
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentMinSize)
        .commands { FolioCommands(book: book) }
    }
}

@MainActor
final class FolioDelegate: NSObject, NSApplicationDelegate {
    static let book: Notebook = {
        #if DEBUG
        if let path = ProcessInfo.processInfo.environment["FOLIO_TEST_LIBRARY"] {
            return Notebook(directory: URL(filePath: path, directoryHint: .isDirectory))
        }
        #endif
        return Notebook()
    }()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSWindow.allowsAutomaticWindowTabbing = false
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let book = Self.book
        CanvasTextEditor.finishActive()
        while !book.flush() {
            let warning = NSAlert()
            warning.alertStyle = .critical
            warning.messageText = "Couldn’t save your notes"
            warning.informativeText = (book.saveFailure ?? "") + " Quitting now will lose your unsaved edits."
            warning.addButton(withTitle: "Try Again")
            warning.addButton(withTitle: "Cancel")
            warning.addButton(withTitle: "Quit Without Saving")
            switch warning.runModal() {
            case .alertFirstButtonReturn: continue
            case .alertThirdButtonReturn: return .terminateNow
            default: return .terminateCancel
            }
        }
        return .terminateNow
    }
}

@MainActor
struct FolioCommands: Commands {
    @ObservedObject var book: Notebook
    private var editable: Bool { book.selected != nil && book.filter != .trash }

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Note", action: book.newNote)
                .keyboardShortcut("n").disabled(book.loadFailure != nil)
            Button("Import PDF…") { book.choosePDF() }
                .keyboardShortcut("o").disabled(book.loadFailure != nil || book.importingPDF)
            Button("New Folder…") { book.folderPrompt = FolderPrompt(folder: nil) }
                .keyboardShortcut("n", modifiers: [.shift, .command]).disabled(book.loadFailure != nil)
            Divider()
            Button("Save") { book.flush() }.keyboardShortcut("s")
            Button("Export as Rich Text…") {
                if let note = book.selected { book.export(note, as: .rtf) }
            }.keyboardShortcut("e", modifiers: [.shift, .command]).disabled(!editable)
            Button("Export as Plain Text…") {
                if let note = book.selected { book.export(note, as: .plainText) }
            }.disabled(!editable)
            Button("Export Drawings as PDF…") {
                if let note = book.selected { book.export(note, as: .pdf) }
            }.disabled(!editable || book.selected?.drawingPages == nil)
        }
        CommandGroup(after: .pasteboard) {
            Divider()
            Button("Search Notes") { book.focus(.search) }.keyboardShortcut("f")
        }
        CommandGroup(after: .sidebar) {
            Button(book.focusMode ? "Exit Focus Mode" : "Focus Mode") { book.focusMode.toggle() }
                .keyboardShortcut("f", modifiers: [.shift, .command])
                .disabled(book.selected == nil)
        }
        CommandMenu("Note") {
            Button(book.selected?.isPinned == true ? "Unpin" : "Pin") {
                if let id = book.selection { book.pin(id) }
            }.keyboardShortcut("p", modifiers: [.command, .shift]).disabled(!editable)
            Button(book.selected?.isFavorite == true ? "Remove from Favorites" : "Add to Favorites") {
                if let id = book.selection { book.favorite(id) }
            }.keyboardShortcut("d", modifiers: [.command, .shift]).disabled(!editable)
            Button("Duplicate Note") {
                if let note = book.selected { book.duplicate(note) }
            }.keyboardShortcut("d").disabled(!editable)
            Divider()
            Button(book.filter == .trash ? "Restore Note" : "Move to Trash") {
                guard let id = book.selection else { return }
                if book.filter == .trash { book.restore(id) } else { book.trash(id) }
            }.keyboardShortcut(.delete).disabled(book.selected == nil)
        }
        CommandMenu("Format") {
            Group {
                Button("Body") { book.editor.perform(.body) }.keyboardShortcut("0")
                Button("Heading") { book.editor.perform(.heading) }.keyboardShortcut("1")
                Button("Subheading") { book.editor.perform(.subheading) }.keyboardShortcut("2")
                Divider()
                Button("Bold") { book.editor.perform(.bold) }.keyboardShortcut("b")
                Button("Italic") { book.editor.perform(.italic) }.keyboardShortcut("i")
                Button("Underline") { book.editor.perform(.underline) }.keyboardShortcut("u")
                Button("Strikethrough") { book.editor.perform(.strikethrough) }
                    .keyboardShortcut("x", modifiers: [.shift, .command])
            }.disabled(!editable)
            Divider()
            Group {
                Button("Checklist") { book.editor.perform(.checklist) }.keyboardShortcut("l", modifiers: [.shift, .command])
                Button("Bulleted List") { book.editor.perform(.bullet) }
                Button("Numbered List") { book.editor.perform(.numbered) }
                Button("Quote") { book.editor.perform(.quote) }
            }.disabled(!editable)
        }
    }
}

private struct Workspace: View {
    @EnvironmentObject private var book: Notebook
    @FocusState private var focus: FocusTarget?

    var body: some View {
        VStack(spacing: 0) {
            if let failure = book.loadFailure {
                VStack(spacing: 16) {
                    Text("Couldn’t open your notes").font(.title.bold())
                    Text(failure)
                    Button("Try Again") { book.reload() }
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                if let issue = book.saveFailure {
                    HStack {
                        Label("Changes haven’t been saved. " + issue, systemImage: "exclamationmark.triangle")
                        Spacer()
                        Button("Retry") { book.flush() }
                    }.padding(.horizontal, 20).padding(.top, 32).padding(.bottom, 8).background(Color.softClay)
                }
                GeometryReader { geometry in
                    let compact = geometry.size.width < 1060 && !book.focusMode
                    HStack(spacing: 0) {
                        if !book.focusMode {
                            Sidebar().frame(width: compact ? 188 : 216)
                            Rule(vertical: true)
                            NoteList(focus: $focus).frame(width: compact ? 242 : 284)
                            Rule(vertical: true)
                        }
                        if let note = book.selected {
                            NotePage(note: note, focus: $focus, compact: compact)
                        } else {
                            NoSelection()
                        }
                    }
                }
            }
        }
        .disabled(book.importingPDF)
        .overlay {
            if book.importingPDF {
                ZStack {
                    Color.black.opacity(0.12).contentShape(Rectangle())
                    ProgressView("Importing PDF…")
                        .padding(.horizontal, 36).padding(.vertical, 24)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
                }
            }
        }
        .frame(minWidth: 920, minHeight: 570)
        .background(Color.paper)
        .foregroundStyle(Color.ink)
        .ignoresSafeArea()
        .onChange(of: book.requestedFocus) { _, target in
            guard let target else { return }
            book.requestedFocus = nil
            // A newly selected note creates a different title field. Focus it once mounted.
            DispatchQueue.main.async { focus = target }
        }
        .sheet(item: $book.folderPrompt) { prompt in FolderSheet(folder: prompt.folder) }
        .alert(item: $book.removal) { item in removalAlert(item) }
        .alert("Folio", isPresented: Binding(get: { book.notice != nil }, set: { if !$0 { book.notice = nil } })) {
            Button("OK", role: .cancel) { book.notice = nil }
        } message: { Text(book.notice ?? "") }
    }

    private func removalAlert(_ item: Removal) -> Alert {
        let title: String
        let detail: String
        let button: String
        switch item {
        case .folder(let folder):
            title = "Delete “\(folder.name)”?"
            detail = "Your notes will stay in All Notes. Notes already in Trash will stay there."
            button = "Delete Folder"
        case .note(let note):
            title = "Delete “\(note.displayTitle)” permanently?"
            detail = "You won’t be able to restore this note from Trash."
            button = "Delete Permanently"
        case .trash:
            title = "Empty Trash?"
            detail = "This permanently deletes all notes in Trash, including notes hidden by your search."
            button = "Empty Trash"
        }
        return Alert(title: Text(title), message: Text(detail),
                     primaryButton: .destructive(Text(button)) { book.remove(item) }, secondaryButton: .cancel())
    }
}
