import Foundation

public enum CollectionFilter: Hashable {
    case all, favorites, trash, folder(UUID)

    public func contains(_ note: FolioNote) -> Bool {
        if self == .trash { return note.trashedAt != nil }
        if note.trashedAt != nil { return false }
        switch self {
        case .folder(let id): return id == note.folderID
        case .favorites: return note.isFavorite
        default: return true
        }
    }
}

public enum NoteOrder: String, CaseIterable {
    case edited = "Last edited"
    case created = "Date created"
    case title = "Title"

    public func sortedNotes(in library: FolioLibrary, filter: CollectionFilter, query: String) -> [FolioNote] {
        let words = query.split(whereSeparator: \.isWhitespace)
        let matches = library.notes.filter { note in
            filter.contains(note) && words.allSatisfy {
                note.title.localizedStandardContains(String($0)) ||
                note.body.localizedStandardContains(String($0)) ||
                note.hasDrawingText(matching: String($0))
            }
        }
        return matches.sorted { lhs, rhs in
            if filter == .trash { return (lhs.trashedAt ?? .distantPast) > (rhs.trashedAt ?? .distantPast) }
            if lhs.isPinned != rhs.isPinned { return lhs.isPinned }
            switch self {
            case .edited: return lhs.modifiedAt > rhs.modifiedAt
            case .created: return lhs.createdAt > rhs.createdAt
            case .title: return lhs.displayTitle.localizedStandardCompare(rhs.displayTitle) == .orderedAscending
            }
        }
    }
}

extension FolioNote {
    fileprivate func hasDrawingText(matching query: String) -> Bool {
        drawingPages?.contains { page in
            page.pdf?.fileName.localizedStandardContains(query) == true ||
                page.objects.contains { item in item.text?.localizedStandardContains(query) == true }
        } ?? false
    }

    public var displayTitle: String {
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !name.isEmpty { return name }
        let text = body.replacingOccurrences(of: "\u{FFFC}", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty { return String(text.prefix(80).prefix(while: { !$0.isNewline })) }
        if body.utf16.contains(0xFFFC) { return "Image note" }
        if let name = drawingPages?.first(where: { $0.pdf != nil })?.pdf?.fileName { return name }
        return drawingPages == nil ? "Untitled" : "Drawing"
    }

    public var plainText: String {
        [title, body.replacingOccurrences(of: "\u{FFFC}", with: "")]
            .filter { !$0.isEmpty }.joined(separator: "\n\n")
    }
}
