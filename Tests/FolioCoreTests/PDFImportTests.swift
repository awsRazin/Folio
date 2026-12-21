import CoreGraphics
import FolioCore
import Foundation
import PDFKit
import Testing

struct PDFImportTests {
    private func withStore(_ check: (LibraryStore, URL) throws -> Void) throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try check(LibraryStore(directory: folder.appending(path: "Library")), folder.appending(path: "Class notes.pdf"))
    }

    private func makePDF(at url: URL, options: [String: Any] = [:]) throws {
        var media = CGRect(x: 0, y: 0, width: 600, height: 800)
        let pdf = try #require(CGContext(url as CFURL, mediaBox: &media, options as CFDictionary))
        for page in 1...2 {
            pdf.beginPDFPage(nil)
            pdf.fill(CGRect(x: page * 10, y: 50, width: 30, height: 20))
            pdf.endPDFPage()
        }
        pdf.closePDF()
    }

    @Test func eachPageUsesOneLocalCopyWithItsOwnGeometryAndInk() throws {
        try withStore { store, source in
            try makePDF(at: source)
            let document = try #require(PDFDocument(url: source))
            let second = try #require(document.page(at: 1))
            second.setBounds(CGRect(x: 24, y: 50, width: 510, height: 650), for: .cropBox)
            second.rotation = 90
            let bytes = try #require(document.dataRepresentation())
            try bytes.write(to: source, options: .atomic)

            var pages = try store.importPDF(from: source)
            let references = pages.compactMap(\.pdf)
            try #require(references.count == 2)
            #expect(references.map(\.pageNumber) == [1, 2])
            #expect(references[0].size == CGSize(width: 600, height: 800))
            #expect(references[1].size == CGSize(width: 650, height: 510))
            #expect(references[1].fileName == source.lastPathComponent)
            let id = references[0].documentID
            #expect(references[1].documentID == id)
            #expect(pages[0].id != pages[1].id)
            #expect(pages.allSatisfy { $0.paper == .blank && $0.objects.isEmpty && $0.strokes.isEmpty })

            var stroke = InkStroke(tool: .pen, color: 0x323233, width: 3)
            stroke.append(CGPoint(x: 55, y: 18))
            pages[1].strokes.append(stroke)
            var note = FolioNote(title: "Class")
            note.drawingPages = pages
            let library = FolioLibrary(notes: [note])
            try store.save(library)
            try FileManager.default.removeItem(at: source)

            #expect(try store.load() == library)
            let copy = store.pdfURL(for: id)
            #expect(try Data(contentsOf: copy) == bytes)
            let files = try FileManager.default.contentsOfDirectory(atPath: copy.deletingLastPathComponent().path)
            #expect(files == [id.uuidString + ".pdf"])
            #expect(CGPDFDocument(copy as CFURL)?.numberOfPages == 2)
        }
    }

    @Test func separateImportsOfTheSamePathAreIndependent() throws {
        try withStore { store, source in
            try makePDF(at: source)
            let link = source.deletingLastPathComponent().appending(path: "Link.pdf")
            try FileManager.default.createSymbolicLink(at: link, withDestinationURL: source)
            let first = try #require(try store.importPDF(from: link).first?.pdf)
            let second = try #require(try store.importPDF(from: source).first?.pdf)
            try FileManager.default.removeItem(at: source)
            #expect(first.documentID != second.documentID)
            #expect(first.fileName == link.lastPathComponent)
            for id in [first.documentID, second.documentID] {
                #expect(CGPDFDocument(store.pdfURL(for: id) as CFURL)?.numberOfPages == 2)
            }
        }
    }

    @Test func invalidSecondPageRejectsTheWholeDocument() throws {
        try withStore { store, source in
            try makePDF(at: source)
            let document = try #require(PDFDocument(url: source))
            let second = try #require(document.page(at: 1))
            second.setBounds(CGRect(x: 5, y: 10, width: 2, height: 760), for: .cropBox)
            let bytes = try #require(document.dataRepresentation())
            try bytes.write(to: source, options: .atomic)
            #expect(throws: PDFImportError.invalidPage(2)) { try store.importPDF(from: source) }
            let folder = store.pdfURL(for: UUID()).deletingLastPathComponent()
            #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).isEmpty)
        }
    }

    @Test func unreadableAndProtectedFilesLeaveExistingNotesUntouched() throws {
        try withStore { store, source in
            let library = FolioLibrary(notes: [FolioNote(title: "Existing")])
            try store.save(library)
            try Data("broken".utf8).write(to: source)
            #expect(throws: PDFImportError.unreadable) { try store.importPDF(from: source) }
            try makePDF(at: source, options: [kCGPDFContextOwnerPassword as String: "owner",
                                               kCGPDFContextUserPassword as String: "read"])
            #expect(throws: PDFImportError.locked) { try store.importPDF(from: source) }
            try makePDF(at: source, options: [kCGPDFContextOwnerPassword as String: "owner",
                                               kCGPDFContextAllowsCopying as String: false])
            #expect(throws: PDFImportError.restricted) { try store.importPDF(from: source) }
            let folder = store.pdfURL(for: UUID()).deletingLastPathComponent()
            #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).isEmpty)
            #expect(try store.load() == library)
        }
    }
}
