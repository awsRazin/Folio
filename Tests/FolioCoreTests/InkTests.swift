import CoreGraphics
import FolioCore
import Foundation
import Testing

struct InkTests {
    @Test func pressureAndGeometrySurvivePacking() throws {
        var pen = InkStroke(tool: .pen, color: 0x34353A, width: 5)
        pen.append(CGPoint(x: -1.5, y: 10.25), pressure: 0)
        pen.append(CGPoint(x: 27.05, y: 34.1), pressure: 0.5)
        pen.append(CGPoint(x: 864, y: 1120), pressure: 1)
        let restored = try JSONDecoder().decode(InkStroke.self, from: JSONEncoder().encode(pen))
        #expect(restored == pen)
        #expect(restored.count == 3)
        #expect(restored[0].location == CGPoint(x: -1.5, y: 10.25))
        #expect(abs(restored[1].location.x - 27.05) < 0.04)
        #expect(restored[2].location == CGPoint(x: 864, y: 1120))
        #expect(restored[0].width < restored[1].width)
        #expect(restored[1].width < restored[2].width)
        #expect(restored[2].width == 5)
    }

    @Test func mouseAndMarkerUseSelectedWidth() {
        var pen = InkStroke(tool: .pen, color: 0, width: 4)
        pen.append(.zero)
        #expect(pen[0].width == 4)
        for tool in [InkStroke.Tool.highlighter, .eraser] {
            var marker = InkStroke(tool: tool, color: 0, width: 27)
            marker.append(.zero, pressure: 0.1)
            #expect(marker[0].width == 27)
        }
    }

    @Test func drawingsStayWithTheNoteAcrossSaveRestoreAndDuplication() throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = LibraryStore(directory: folder)
        var note = FolioNote(title: "Graph", body: "Typed details", rtf: Data([10, 20]))
        let legacy = try JSONEncoder().encode(note)
        #expect(!String(decoding: legacy, as: UTF8.self).contains("drawingPages"))
        #expect(try JSONDecoder().decode(FolioNote.self, from: legacy).drawingPages == nil)
        var ink = InkStroke(tool: .pen, color: 0x244FA7, width: 2)
        ink.append(CGPoint(x: 55, y: 60))
        ink.append(CGPoint(x: 100, y: 180))
        note.drawingPages = [InkPage(paper: .grid, strokes: [ink]), InkPage(paper: .blank)]
        var copy = note
        copy.id = UUID()
        copy.drawingPages?[0].strokes = []
        note.trashedAt = Date()
        try store.save(FolioLibrary(notes: [note, copy]))
        let restored = try #require(try LibraryStore(directory: folder).load())
        #expect(restored.notes == [note, copy])
        #expect(restored.notes.first?.drawingPages?.first?.strokes == [ink])
    }
}
