import SwiftUI
import FolioCore

enum Theme: String, CaseIterable {
    case system = "System", light = "Light", dark = "Dark"
    var scheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

struct Sidebar: View {
    @EnvironmentObject private var book: Notebook
    @Environment(\.colorScheme) private var scheme
    @AppStorage("theme") private var theme = Theme.system

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                if let logo = Resources.logo {
                    Image(nsImage: logo).resizable().frame(width: 38, height: 38)
                        .accessibilityHidden(true)
                }
                Text("Folio").font(.system(size: 27, weight: .semibold, design: .serif))
                    .tracking(-0.8)
                Spacer()
                Menu {
                    Picker("Appearance", selection: $theme) {
                        ForEach(Theme.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }.pickerStyle(.inline)
                } label: {
                    ToolIcon(symbol: "circle.lefthalf.filled", size: 15)
                }.iconMenu("Appearance")
            }
            .padding(.leading, 16).padding(.trailing, 12)
            .padding(.top, 40)

            Button(action: book.newNote) {
                HStack(spacing: 9) {
                    Image(systemName: "square.and.pencil").font(.system(size: 15, weight: .medium))
                    Text("New Note").font(.system(size: 14, weight: .semibold))
                    Spacer()
                    Text("⌘N").font(.system(size: 12, weight: .medium)).opacity(0.86)
                }
            }
            .buttonStyle(TerracottaButton()).padding(.horizontal, 16)
            .padding(.top, 18).padding(.bottom, 22)
            .help("New Note (⌘N)")

            ScrollView {
                VStack(spacing: 3) {
                    entry(.all, title: "All Notes", icon: "doc.on.doc")
                    entry(.favorites, title: "Favorites", icon: "star")
                    entry(.trash, title: "Trash", icon: "trash")
                    HStack {
                        Caption("Folders")
                        Spacer()
                        ToolButton("plus", "New Folder (⇧⌘N)", size: 13) {
                            book.folderPrompt = FolderPrompt(folder: nil)
                        }
                    }
                    .padding(.leading, 11).padding(.trailing, 2)
                    .padding(.top, 21).padding(.bottom, 2)
                    ForEach(book.library.folders) { folder in
                        FolderRow(folder: folder) {
                            entry(.folder(folder.id), title: folder.name, icon: "folder")
                        }
                    }
                }.padding(.horizontal, 12)
            }
            .scrollIndicators(.automatic)
            if let art = Resources.landscape {
                Image(nsImage: art).resizable().scaledToFit()
                    .brightness(scheme == .dark ? 0.2 : 0)
                    .opacity(scheme == .dark ? 0.74 : 0.85)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .background(Color.shelf)
    }

    private func entry(_ filter: CollectionFilter, title: String, icon: String) -> some View {
        let selected = filter == book.filter
        let count = book.library.notes.lazy.filter(filter.contains).count
        return Button { book.show(filter) } label: {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .symbolVariant(selected ? .fill : .none)
                    .font(.system(size: 15, weight: .regular))
                    .frame(width: 19)
                    .foregroundStyle(selected ? Color.clay : Color.quiet)
                Text(title).font(.system(size: 14, weight: selected ? .semibold : .regular))
                    .lineLimit(1)
                Spacer(minLength: 4)
                Text(String(count))
                    .font(.system(size: 12, weight: .medium)).monospacedDigit()
                    .foregroundStyle(selected ? Color.clay : Color.faint)
            }
            .foregroundStyle(selected ? Color.clay : Color.ink)
            .padding(.horizontal, 11)
            .frame(height: 36)
            .modifier(HoverSurface(fill: selected ? .softClay : .clear, radius: 8))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .help(title)
    }
}

private struct FolderRow<Content: View>: View {
    @EnvironmentObject private var book: Notebook
    @State private var hovering = false
    @State private var targeted = false
    let folder: FolioFolder
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
            .overlay(alignment: .trailing) {
                if hovering {
                    Menu { actions } label: { ToolIcon(symbol: "ellipsis", size: 13) }
                        .iconMenu("Folder Options")
                        .background(book.filter == .folder(folder.id) ? Color.softClay : Color.shelf,
                                    in: RoundedRectangle(cornerRadius: 6))
                        .padding(.trailing, 3)
                }
            }
            .overlay {
                if targeted { RoundedRectangle(cornerRadius: 8).stroke(Color.clay, lineWidth: 1.5) }
            }
            .onHover { hovering = $0 }
            .contextMenu { actions }
            .dropDestination(for: String.self) { values, _ in
                guard let value = values.first, value.hasPrefix("folio-note:"),
                      let id = UUID(uuidString: String(value.dropFirst(11))),
                      book.library.notes.contains(where: { $0.id == id && $0.trashedAt == nil }) else { return false }
                book.move(id, to: folder.id)
                return true
            } isTargeted: { targeted = $0 }
    }

    @ViewBuilder private var actions: some View {
        Button("Rename Folder…", systemImage: "pencil") { book.folderPrompt = FolderPrompt(folder: folder) }
        Button("Delete Folder…", systemImage: "trash", role: .destructive) { book.removal = .folder(folder) }
    }
}

struct FolderSheet: View {
    @EnvironmentObject private var book: Notebook
    @State private var name: String
    @FocusState private var editing: Bool
    let original: FolioFolder?

    init(folder: FolioFolder?) {
        self.original = folder
        _name = State(initialValue: folder?.name ?? "")
    }

    private var duplicate: Bool {
        book.library.folders.contains {
            $0.id != original?.id && $0.name.localizedCaseInsensitiveCompare(
                name.trimmingCharacters(in: .whitespacesAndNewlines)) == .orderedSame
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(original == nil ? "New Folder" : "Rename Folder").font(.title2.bold())
            TextField("Folder name", text: $name).textFieldStyle(.roundedBorder).focused($editing)
            if duplicate { Text("A folder already has this name.").foregroundStyle(Color.clay) }
            HStack {
                Spacer()
                Button("Cancel") { book.folderPrompt = nil }.keyboardShortcut(.cancelAction)
                Button(original == nil ? "Create" : "Rename") { book.saveFolder(original, name: name) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(duplicate || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(24).frame(width: 360).onAppear { editing = true }
    }
}
