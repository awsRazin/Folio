import CoreGraphics
import FolioCore
import Foundation
import Testing

struct DrawingSelectionTests {
    private func stroke(_ tool: InkStroke.Tool, _ width: CGFloat, _ points: CGPoint...) -> InkStroke {
        var ink = InkStroke(tool: tool, color: 0x354F87, width: width)
        for point in points { ink.append(point) }
        return ink
    }

    @Test func marqueeIncludesOnlyEnclosedObjectsAndVisibleInk() {
        let line = PageObject(.shape(.line), frame: CGRect(x: 20, y: 20, width: 70, height: 0))
        let image = PageObject(.image(Data([1, 2])), frame: CGRect(x: 64, y: 48, width: 48, height: 40))
        let pen = stroke(.pen, 4, CGPoint(x: 10, y: 30), CGPoint(x: 60, y: 30))
        let covered = stroke(.pen, 4, CGPoint(x: 50, y: 50))
        let erased = stroke(.eraser, 8, CGPoint(x: 50, y: 50))
        let marker = stroke(.highlighter, 8, CGPoint(x: 99, y: 78))
        let page = InkPage(strokes: [pen, covered, erased, marker], objects: [line, image])
        var selected = DrawingSelection.marquee(CGRect(x: 100, y: 100, width: -100, height: -100), in: page)
        #expect(selected == DrawingSelection(objectIDs: [line.id], strokes: [0]))
        #expect(selected.count == 2)
        #expect(DrawingSelection.stroke(at: CGPoint(x: 55, y: 50), tolerance: 5, in: page) == nil)
        selected.toggle(DrawingSelection(objectIDs: [line.id], strokes: [3]))
        #expect(selected == DrawingSelection(strokes: [0, 3]))
        selected.toggle(selected)
        #expect(selected.isEmpty)
        #expect(selected.bounds(in: page).isNull)
    }

    @Test func hitTestingFollowsTheVisiblePaintOrder() {
        let pen = stroke(.pen, 4, CGPoint(x: 10, y: 30), CGPoint(x: 90, y: 30))
        let marker = stroke(.highlighter, 12, CGPoint(x: 25, y: 30))
        let erased = stroke(.eraser, 16, CGPoint(x: 50, y: 20), CGPoint(x: 50, y: 40))
        var page = InkPage(strokes: [pen, marker, erased])
        #expect(DrawingSelection.stroke(at: CGPoint(x: 25, y: 30), tolerance: 0, in: page) == 1)
        #expect(DrawingSelection.stroke(at: CGPoint(x: 50, y: 30), tolerance: 3, in: page) == nil)
        #expect(DrawingSelection.stroke(at: CGPoint(x: 72, y: 34), tolerance: 0, in: page) == nil)
        #expect(DrawingSelection.stroke(at: CGPoint(x: 72, y: 34), tolerance: 3, in: page) == 0)
        let outlines = DrawingSelection(strokes: [0, 1]).inkOutlines(in: page)
        #expect(outlines.contains { $0.contains(CGPoint(x: 25, y: 35)) })
        #expect(!outlines.contains { $0.contains(CGPoint(x: 50, y: 30)) })
        page.strokes.append(stroke(.pen, 3, CGPoint(x: 50, y: 30)))
        #expect(DrawingSelection.stroke(at: CGPoint(x: 50, y: 30), tolerance: 1, in: page) == 3)
    }

    @Test func marksOnThePaperEdgeCanBeSelectedAndMovedBackInside() {
        let dot = stroke(.pen, 6, .zero)
        var page = InkPage(strokes: [dot])
        let selected = DrawingSelection.marquee(CGRect(x: 0, y: 0, width: 20, height: 20), in: page)
        #expect(selected.strokes == [0])
        selected.move(by: CGPoint(x: -10, y: 24), in: &page)
        #expect(page.strokes[0][0].location == CGPoint(x: 0, y: 24))
        selected.move(by: CGPoint(x: 5000, y: 5000), in: &page)
        #expect(page.strokes[0][0].location == CGPoint(x: InkPage.size.width - 3, y: InkPage.size.height - 3))
    }

    @Test func mixedGroupMovesAsOneAndPreservesPressure() {
        let sticker = PageObject(.sticker("🌟"), frame: CGRect(x: 30, y: 100, width: 32, height: 32))
        let label = PageObject(.text("Graph"), frame: CGRect(x: 180, y: 1040, width: 84, height: 48))
        var ink = InkStroke(tool: .pen, color: 0x7E371C, width: 4)
        ink.append(CGPoint(x: 12, y: 110))
        ink.append(CGPoint(x: 33.25, y: 120.5), pressure: 0.42)
        ink.append(CGPoint(x: 52, y: 140), pressure: 0.1)
        var page = InkPage(strokes: [ink], objects: [label, sticker])
        let group = DrawingSelection(objectIDs: [label.id], strokes: [0])
        let request = CGPoint(x: -400, y: 400)
        let delta = group.clampedOffset(request, in: page)
        #expect(delta == CGPoint(x: -10, y: 32))
        let moved = group.move(by: request, in: &page)
        #expect(moved == group)
        #expect(page.objects[0].frame == label.frame.offsetBy(dx: delta.x, dy: delta.y))
        #expect(page.objects[1] == sticker)
        #expect(page.strokes[0][1].location == CGPoint(x: 23.25, y: 152.5))
        #expect(page.strokes[0][1].width == ink[1].width)
        #expect(page.strokes[0].eraserMasks == nil)
        moved.move(by: CGPoint(x: 10, y: -32), in: &page)
        #expect(page.strokes == [ink])
    }

    @Test func movingPartlyErasedInkKeepsItsHolesWithoutErasingOtherInk() throws {
        let pen = stroke(.pen, 6, CGPoint(x: 20, y: 30), CGPoint(x: 100, y: 30))
        let origin = stroke(.highlighter, 10, CGPoint(x: 60, y: 15), CGPoint(x: 60, y: 90))
        let eraser = stroke(.eraser, 20, CGPoint(x: 60, y: 30))
        let otherEraser = stroke(.eraser, 20, CGPoint(x: 140, y: 30))
        let destination = stroke(.pen, 4, CGPoint(x: 160, y: 30))
        var page = InkPage(strokes: [pen, origin, eraser, otherEraser, destination])
        let moved = DrawingSelection(strokes: [0]).move(by: CGPoint(x: 100, y: 0), in: &page)
        #expect(moved == DrawingSelection(strokes: [4]))
        #expect(page.strokes[4].eraserMasks?.count == 1)
        #expect(DrawingSelection.stroke(at: CGPoint(x: 60, y: 30), tolerance: 0, in: page) == nil)
        #expect(DrawingSelection.stroke(at: CGPoint(x: 60, y: 70), tolerance: 0, in: page) == 0)
        #expect(DrawingSelection.stroke(at: CGPoint(x: 140, y: 30), tolerance: 0, in: page) == 4)
        #expect(DrawingSelection.stroke(at: CGPoint(x: 160, y: 30), tolerance: 0, in: page) == 3)
        moved.move(by: CGPoint(x: 0, y: 40), in: &page)
        page = try JSONDecoder().decode(InkPage.self, from: JSONEncoder().encode(page))
        #expect(DrawingSelection.stroke(at: CGPoint(x: 160, y: 70), tolerance: 0, in: page) == nil)
        #expect(DrawingSelection.stroke(at: CGPoint(x: 140, y: 70), tolerance: 0, in: page) == 4)
        moved.delete(in: &page)
        #expect(page.strokes == [origin, eraser, otherEraser, destination])
    }

    @Test func duplicateAndDeleteKeepOriginalsAndIgnoreStaleIndices() {
        let line = PageObject(.shape(.line), frame: CGRect(x: 810, y: 1080, width: 50, height: 20))
        let pen = stroke(.pen, 4, CGPoint(x: 780, y: 1100), CGPoint(x: 840, y: 1100))
        let eraser = stroke(.eraser, 12, CGPoint(x: 810, y: 1100))
        var page = InkPage(strokes: [pen, eraser], objects: [line])
        let original = page
        let selected = DrawingSelection(objectIDs: [line.id], strokes: [-1, 0, 1, 2])
        let copies = selected.duplicate(in: &page)
        #expect(copies == DrawingSelection(objectIDs: [page.objects[1].id], strokes: [2]))
        #expect(!copies.objectIDs.contains(line.id))
        #expect(page.objects[1].frame == line.frame.offsetBy(dx: -28, dy: -28))
        #expect(page.strokes[2][0].location == CGPoint(x: 752, y: 1072))
        #expect(DrawingSelection.stroke(at: CGPoint(x: 782, y: 1072), tolerance: 0, in: page) == nil)
        copies.delete(in: &page)
        #expect(page == original)
        selected.delete(in: &page)
        #expect(page.strokes == [eraser])
        #expect(page.objects.isEmpty)
    }
}
