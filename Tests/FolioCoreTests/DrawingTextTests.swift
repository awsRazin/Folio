import Foundation
import FolioCore
import Testing

struct DrawingTextTests {
    let frame = CGRect(x: 160, y: 182, width: 320, height: 110)

    @Test func findsWordsAcrossDrawingPagesAndTheTypedNote() {
        var note = FolioNote(title: "Calculus", body: "Week three")
        note.drawingPages = [
            InkPage(objects: [PageObject(.text("Amplitude"), frame: frame)]),
            InkPage(objects: [PageObject(.text("Sine wave\nPeriod 2π"), frame: frame)])
        ]
        let library = FolioLibrary(notes: [FolioNote(title: "Amplitude"), note])
        let results = NoteOrder.edited.sortedNotes(in: library, filter: .all, query: "sine Amplitude three")
        #expect(results.map(\.id) == [note.id])
        #expect(NoteOrder.title.sortedNotes(in: library, filter: .all, query: "2π").count == 1)
        #expect(NoteOrder.edited.sortedNotes(in: library, filter: .trash, query: "sine").isEmpty)
    }

    @Test func drawingTextAndGeometryRoundTripTogether() throws {
        var label = PageObject(.text("কোণ\ny = sin(x)"), frame: frame, color: 0x305BD1)
        label.fontSize = 32
        label.bold = true
        var wave = PageObject(.shape(.sine), frame: frame)
        wave.wavePhase = 0.3
        wave.waveCycles = 2.125
        var triangle = PageObject(.shape(.triangle), frame: frame)
        triangle.vertices = [.zero, CGPoint(x: 1, y: 0.2), CGPoint(x: 0, y: 1)]
        let page = InkPage(objects: [label, wave, triangle])
        let reloaded = try JSONDecoder().decode(InkPage.self, from: JSONEncoder().encode(page))
        #expect(reloaded == page)
        #expect(!label.locksAspect)
        #expect(!PageShape.sine.canFill)
    }
}
