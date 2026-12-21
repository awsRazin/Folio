import AppKit
import PDFKit
import Testing
import FolioCore
@testable import Folio

@MainActor
struct PDFDrawingTests {
    private func slides() -> [InkPage] {
        let id = UUID()
        return (1...3).map { number in
            InkPage(paper: .blank, pdf: PDFPageReference(documentID: id, fileName: "Slides.pdf",
                    pageNumber: number, size: CGSize(width: 800, height: 450)))
        }
    }

    @Test func insertSlidesInOrderInOneUndoStep() {
        let start = [InkPage(paper: .dots), InkPage(paper: .grid)]
        var saved = start
        let session = DrawingSession(pages: start) { saved = $0 }
        let deck = slides()
        session.insertPDF(deck)
        #expect(saved == [start[0]] + deck + [start[1]])
        #expect(session.index == 1)
        session.history.undo()
        #expect(saved == start)
        #expect(session.index == 0)
        session.history.redo()
        #expect(session.page == deck[0])
        #expect(saved.count == 5)
    }

    @Test func blankPlaceholderDisappearsAndLaserRemainsTransient() {
        var saved: [InkPage] = []
        let session = DrawingSession(pages: []) { saved = $0 }
        let deck = slides()
        session.insertPDF(deck)
        #expect(saved == deck)
        session.choose(.laser)
        session.go(1)
        #expect(session.mode == .laser)
        #expect(session.page == deck[1])
        session.toggleLaser()
        #expect(session.mode == .ink)
        #expect(saved == deck)
        var pen = InkStroke(tool: .pen, color: 0x222222, width: 3)
        pen.append(CGPoint(x: 1040, y: 500))
        session.commit(pen, autoShape: false)
        #expect(saved[1].strokes == [pen])
        #expect(saved[1].pdf == deck[1].pdf)
        #expect(saved[0] == deck[0] && saved[2] == deck[2])
    }

    @Test func exportPreservesTheOriginalPageAndOverlaysFolioAnnotations() throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "Lecture.pdf")
        var box = CGRect(x: 0, y: 0, width: 320, height: 180)
        let source = try #require(CGContext(url as CFURL, mediaBox: &box, nil))
        source.beginPDFPage(nil)
        source.setFillColor(CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1))
        source.fill(CGRect(x: 0, y: 150, width: 30, height: 30))
        source.endPDFPage()
        source.closePDF()
        let store = LibraryStore(directory: folder.appending(path: "Library"))
        var page = try #require(try store.importPDF(from: url).first)
        page.objects = [PageObject(.text("Class notes"), frame: CGRect(x: 80, y: 240, width: 410, height: 90))]
        var pen = InkStroke(tool: .pen, color: 0x0000FF, width: 55)
        pen.append(CGPoint(x: 50, y: 52))
        pen.append(CGPoint(x: 450, y: 52))
        var eraser = InkStroke(tool: .eraser, color: 0, width: 45)
        eraser.append(CGPoint(x: 50, y: 52))
        page.strokes = [pen, eraser]

        let data = try InkRenderer.pdf([page, InkPage()], pdfURL: store.pdfURL(for:))
        let pdf = try #require(PDFDocument(data: data))
        #expect(pdf.pageCount == 2)
        let first = try #require(pdf.page(at: 0))
        #expect(first.bounds(for: .mediaBox) == box)
        #expect(first.string?.contains("Class notes") == true)
        #expect(pdf.page(at: 1)?.bounds(for: .mediaBox).size == InkPage.size)
        let image = try #require(FolioImage.bitmap(width: 320, height: 180))
        first.draw(with: .mediaBox, to: image)
        let pixels = try #require(image.data).assumingMemoryBound(to: UInt8.self)
        let erased = image.bytesPerRow * 15 + 14 * 4
        let ink = image.bytesPerRow * 15 + 70 * 4
        #expect(pixels[erased] > 245 && pixels[erased + 2] < 10)
        #expect(pixels[ink] < 10 && pixels[ink + 2] > 245)
        #expect(throws: PDFBackdrop.Unavailable.self) { try InkRenderer.pdf([page]) }
    }
}
