import CoreGraphics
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

public enum PDFImportError: LocalizedError, Equatable {
    case unreadable, locked, restricted, invalidPage(Int)

    public var errorDescription: String? {
        switch self {
        case .unreadable:
            return "Choose a readable PDF with at least one page."
        case .locked:
            return "This PDF needs a password. Choose an unlocked copy."
        case .restricted:
            return "This PDF restricts copying or annotations. Choose a copy that permits both."
        case .invalidPage(let number):
            return "Folio couldn’t read page \(number). Check the PDF and try again."
        }
    }
}

extension LibraryStore {
    public func pdfURL(for documentID: UUID) -> URL {
        directory.appending(path: "PDFs", directoryHint: .isDirectory)
            .appending(path: documentID.uuidString + ".pdf")
    }

    /// Validate the staged copy so every page references the exact bytes that
    /// were inspected, even if the original is changed or removed later.
    public func importPDF(from source: URL) throws -> [InkPage] {
        try Task.checkCancellation()
        guard source.isFileURL else { throw PDFImportError.unreadable }
        let scoped = source.startAccessingSecurityScopedResource()
        defer { if scoped { source.stopAccessingSecurityScopedResource() } }
        let file = source.resolvingSymlinksInPath()
        guard try file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else {
            throw PDFImportError.unreadable
        }

        let id = UUID()
        let destination = pdfURL(for: id)
        let folder = destination.deletingLastPathComponent()
        let temporary = folder.appending(path: ".\(id.uuidString).partial")
        let files = FileManager.default
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        do {
            try files.copyItem(at: file, to: temporary)
            let pages = try inspectPDF(at: temporary, id: id, name: source.lastPathComponent)
            try Task.checkCancellation()
            try files.moveItem(at: temporary, to: destination)
            return pages
        } catch {
            try? files.removeItem(at: temporary)
            throw error
        }
    }

    private func inspectPDF(at url: URL, id: UUID, name: String) throws -> [InkPage] {
        guard let document = CGPDFDocument(url as CFURL) else { throw PDFImportError.unreadable }
        guard document.isUnlocked else { throw PDFImportError.locked }
        guard document.accessPermissions.contains([.allowsContentCopying, .allowsCommenting]) else {
            throw PDFImportError.restricted
        }
        guard document.numberOfPages > 0 else { throw PDFImportError.unreadable }
        var pages: [InkPage] = []
        for number in 1...document.numberOfPages {
            try Task.checkCancellation()
            guard let page = document.page(at: number) else { throw PDFImportError.invalidPage(number) }
            let crop = page.getBoxRect(.cropBox).standardized.intersection(page.getBoxRect(.mediaBox).standardized)
            guard !crop.isEmpty, !crop.isInfinite, crop.width.isFinite, crop.height.isFinite,
                  page.rotationAngle.isMultiple(of: 90) else { throw PDFImportError.invalidPage(number) }
            let size = page.rotationAngle.isMultiple(of: 180)
                ? crop.size : CGSize(width: crop.height, height: crop.width)
            let reference = PDFPageReference(documentID: id, fileName: name, pageNumber: number, size: size)
            // Leave enough room for the drawing controls even on very wide or tall pages.
            let canvas = reference.canvasSize
            guard canvas.width.isFinite, canvas.height.isFinite, min(canvas.width, canvas.height) >= 20 else {
                throw PDFImportError.invalidPage(number)
            }
            pages.append(InkPage(paper: .blank, pdf: reference))
        }
        return pages
    }
}
