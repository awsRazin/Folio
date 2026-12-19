import Foundation
import FolioCore
import Testing

struct LibraryStoreTests {
    private func withStore(_ test: (LibraryStore, URL) throws -> Void) throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        try test(LibraryStore(directory: directory), directory)
    }

    @Test func firstLaunchIsDistinctFromAnEmptyLibrary() throws {
        try withStore { store, _ in
            #expect(try store.load() == nil)
            try store.save(FolioLibrary())
            #expect(try store.load() == FolioLibrary())
        }
    }

    @Test func notesAndMetadataSurviveRelaunch() throws {
        try withStore { store, directory in
            let folder = FolioFolder(name: "Ideas")
            let note = FolioNote(
                title: "Travel ✈️", body: "Dhaka\nঢাকা", rtf: Data([0, 128, 255]),
                folderID: folder.id, isPinned: true, isFavorite: true
            )
            let trash = FolioNote(title: "Draft", trashedAt: Date())
            let library = FolioLibrary(notes: [note, trash], folders: [folder])
            try store.save(library)
            let reopened = LibraryStore(directory: directory)
            #expect(try reopened.load() == library)
        }
    }

    @Test func missingPrimaryUsesTheFirstBackup() throws {
        try withStore { store, directory in
            let first = FolioLibrary(notes: [FolioNote(title: "First")])
            try store.save(first)
            try FileManager.default.removeItem(at: directory.appendingPathComponent("Library.json"))
            var recovered = false
            let contents = try store.load { recovered = true }
            #expect(recovered)
            #expect(contents == first)
        }
    }

    @Test func corruptionRecoversTheLastGoodRevisionAndPreservesDamagedData() throws {
        try withStore { store, directory in
            let first = FolioLibrary(notes: [FolioNote(title: "First")])
            let second = FolioLibrary(notes: [FolioNote(title: "Second")])
            try store.save(first)
            try store.save(second)
            #expect(try store.load() == second)
            let broken = Data("damaged".utf8)
            let primary = directory.appendingPathComponent("Library.json")
            try broken.write(to: primary)
            var recovered = false
            let fallback = try store.load { recovered = true }
            #expect(recovered)
            #expect(fallback == first)
            #expect(try Data(contentsOf: primary) == broken)

            try store.save(second)
            #expect(try store.load() == second)
            let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            let archived = try #require(files.first { $0.lastPathComponent.hasPrefix("Library.damaged.") })
            #expect(try Data(contentsOf: archived) == broken)
        }
    }

    @Test func unreadableLibraryCannotBeOverwritten() throws {
        try withStore { store, directory in
            try store.save(FolioLibrary())
            let broken = Data("damaged".utf8)
            let primary = directory.appendingPathComponent("Library.json")
            let backup = directory.appendingPathComponent("Library.backup.json")
            try broken.write(to: primary)
            try broken.write(to: backup)
            #expect(throws: (any Error).self) { try store.load() }
            #expect(throws: (any Error).self) { try store.save(FolioLibrary()) }
            #expect(try Data(contentsOf: primary) == broken)
            #expect(try Data(contentsOf: backup) == broken)
        }
    }

    @Test func duplicateIdentitiesDoNotReplaceValidData() throws {
        try withStore { store, _ in
            let note = FolioNote(title: "Keep")
            let valid = FolioLibrary(notes: [note])
            try store.save(valid)
            #expect(throws: (any Error).self) {
                try store.save(FolioLibrary(notes: [note, note]))
            }
            #expect(try store.load() == valid)
        }
    }
}
