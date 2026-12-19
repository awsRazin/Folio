import Foundation

/// Use from a single writer. Files are replaced atomically in the same directory.
public struct LibraryStore: Sendable {
    private let directory: URL
    private var primary: URL { directory.appendingPathComponent("Library.json") }
    private var backup: URL { directory.appendingPathComponent("Library.backup.json") }

    public init(directory: URL) {
        self.directory = directory
    }

    /// Returns nil only when neither copy exists. Reading never changes files.
    public func load(onRecovery: (() -> Void)? = nil) throws -> FolioLibrary? {
        guard let snapshot = try readSnapshot() else { return nil }
        if snapshot.recovered { onRecovery?() }
        return snapshot.library
    }

    public func save(_ library: FolioLibrary) throws {
        try validate(library)
        let data = try JSONEncoder().encode(library)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        if let previous = try readSnapshot() {
            if previous.recovered {
                // Keep the good backup and retain any damaged file for manual recovery.
                if let damaged = previous.primaryData {
                    let file = directory.appendingPathComponent("Library.damaged.\(UUID()).json")
                    try damaged.write(to: file, options: .atomic)
                }
            } else if let old = previous.primaryData {
                try old.write(to: backup, options: .atomic)
            }
        } else {
            try data.write(to: backup, options: .atomic)
        }
        try data.write(to: primary, options: .atomic)
    }

    private struct Snapshot {
        let library: FolioLibrary
        let primaryData: Data?
        let recovered: Bool
    }

    private func readSnapshot() throws -> Snapshot? {
        let data = try readIfPresent(primary)
        if let data, let library = try? decode(data) {
            return Snapshot(library: library, primaryData: data, recovered: false)
        }
        guard let fallback = try readIfPresent(backup) else {
            if data != nil { throw CocoaError(.fileReadCorruptFile) }
            return nil
        }
        return Snapshot(library: try decode(fallback), primaryData: data, recovered: true)
    }

    private func readIfPresent(_ url: URL) throws -> Data? {
        do {
            return try Data(contentsOf: url)
        } catch CocoaError.fileReadNoSuchFile {
            return nil
        }
    }

    private func decode(_ data: Data) throws -> FolioLibrary {
        let library = try JSONDecoder().decode(FolioLibrary.self, from: data)
        try validate(library)
        return library
    }

    private func validate(_ library: FolioLibrary) throws {
        guard Set(library.notes.map(\.id)).count == library.notes.count,
              Set(library.folders.map(\.id)).count == library.folders.count else {
            throw CocoaError(.fileReadCorruptFile)
        }
    }
}
