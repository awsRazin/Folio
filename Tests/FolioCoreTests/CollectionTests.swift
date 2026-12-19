import Foundation
import Testing
import FolioCore

struct CollectionTests {
    @Test func searchCombinesTitleAndBodyTerms() {
        let found = FolioNote(title: "Café list", body: "Morning walk in ঢাকা")
        let library = FolioLibrary(notes: [found, FolioNote(title: "Café")])
        #expect(NoteOrder.edited.sortedNotes(in: library, filter: .all, query: "ঢাকা   cafe") == [found])
    }

    @Test func trashIsSeparateEvenForPinnedFavorites() {
        let folder = FolioFolder(name: "Work")
        let note = FolioNote(title: "Draft", folderID: folder.id, isPinned: true, isFavorite: true, trashedAt: Date())
        #expect(!CollectionFilter.favorites.contains(note))
        #expect(!CollectionFilter.all.contains(note))
        #expect(!CollectionFilter.folder(folder.id).contains(note))
        #expect(CollectionFilter.trash.contains(note))
    }

    @Test func pinsRemainFirstInEveryOrder() {
        let pinned = FolioNote(title: "Z", isPinned: true, createdAt: .distantPast)
        let other = FolioNote(title: "A")
        let library = FolioLibrary(notes: [other, pinned])
        for order in NoteOrder.allCases {
            #expect(order.sortedNotes(in: library, filter: .all, query: "") == [pinned, other])
        }
    }

    @Test func bodyOnlyNotesHaveSearchableTitlesWithoutDuplicationInExport() {
        let note = FolioNote(body: "Day one\nThe journey begins")
        #expect(note.displayTitle == "Day one")
        #expect(note.plainText == note.body)
        #expect(FolioNote().displayTitle == "Untitled")
    }
}
