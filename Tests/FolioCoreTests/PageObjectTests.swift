import CoreGraphics
import FolioCore
import Foundation
import Testing

struct PageObjectTests {
    @Test func oldPagesKeepTheirInkWhenAnObjectIsAdded() throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        // A snapshot from the original drawing format, before pages had an objects key.
        let legacy = """
        {"folders":[],"notes":[{
          "id":"7C02513E-CB0B-4CBB-932B-223D3132E8DA","title":"Diagram","body":"Draft",
          "createdAt":1,"modifiedAt":2,"isPinned":false,"isFavorite":false,
          "drawingPages":[{"id":"F2647DD1-DB1F-4F92-9414-BAF09222A28E","paper":"Grid",
            "strokes":[{"tool":"pen","color":0,"width":3,"samples":"AAAAAP8="}]}]
        }]}
        """
        try Data(legacy.utf8).write(to: folder.appending(path: "Library.json"))
        let store = LibraryStore(directory: folder)
        var library = try #require(try store.load())
        let page = try #require(library.notes.first?.drawingPages?.first)
        var stroke = InkStroke(tool: .pen, color: 0, width: 3)
        stroke.append(.zero)
        #expect(page.strokes == [stroke])
        #expect(page.paper == .grid)
        #expect(page.objects.isEmpty)

        let sticker = PageObject(.sticker("sun"), frame: CGRect(x: 20, y: 20, width: 100, height: 100))
        library.notes[0].drawingPages?[0].objects.append(sticker)
        try store.save(library)
        let reopened = try #require(try store.load()?.notes.first?.drawingPages?.first)
        #expect(reopened.id == page.id)
        #expect(reopened.strokes == page.strokes)
        #expect(reopened.objects == [sticker])
    }

    @Test func mixedObjectsRetainImageBytesLayerOrderAndStyle() throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let image = PageObject(.image(Data([0, 20, 127, 128, 255])),
                               frame: CGRect(x: 21.25, y: 15, width: 320, height: 240))
        let sticker = PageObject(.sticker("shootingStar"), frame: CGRect(x: 86, y: 24, width: 96, height: 96))
        let shapes = PageShape.allCases.map {
            PageObject.drawn($0, from: CGPoint(x: 160, y: 250), to: CGPoint(x: 40, y: 175),
                             color: 0x1189AA, width: 5.5, filled: !$0.isLine)
        }
        var note = FolioNote(title: "Mixed page", body: "Keep me")
        note.drawingPages = [InkPage(objects: [image, sticker] + shapes), InkPage(paper: .dots)]
        let library = FolioLibrary(notes: [note])
        try LibraryStore(directory: folder).save(library)
        #expect(try LibraryStore(directory: folder).load() == library)
    }

    @Test func circlesAndSquaresStayRegularNearAnEdge() {
        for shape in [PageShape.circle, .square] {
            let start = CGPoint(x: InkPage.size.width - 60, y: 190)
            var object = PageObject.drawn(shape, from: start, to: CGPoint(x: start.x + 20, y: 90),
                                          color: 0, width: 3, filled: false)
            #expect(object.frame == CGRect(x: start.x, y: 130, width: 60, height: 60))
            object.resize(from: start, to: CGPoint(x: start.x + 30, y: 145))
            #expect(object.frame == CGRect(x: start.x, y: 145, width: 45, height: 45))
        }
    }

    @Test func imagesAndStickersStayProportionalAndOnPaper() {
        for content in [PageObject.Content.image(Data([1])), .sticker("sun")] {
            var item = PageObject(content, frame: CGRect(x: 100, y: 100, width: 200, height: 100))
            item.resize(from: CGPoint(x: 300, y: 200), to: CGPoint(x: -10, y: -250))
            #expect(item.frame == CGRect(x: 0, y: 50, width: 300, height: 150))
            item.move(to: CGPoint(x: 1200, y: -100))
            #expect(item.frame.maxX == InkPage.size.width)
            #expect(item.frame.minY == 0)
            item.move(to: CGPoint(x: -1, y: 1500))
            #expect(item.frame.minX == 0)
            #expect(item.frame.maxY == InkPage.size.height)
        }
    }

    @Test func rectangleCanResizeFreelyOrWithItsRatioLocked() {
        let origin = CGPoint(x: 30, y: 40)
        let target = CGPoint(x: 130, y: 140)
        var free = PageObject(.shape(.rectangle), frame: CGRect(origin: origin, size: CGSize(width: 80, height: 40)))
        var locked = free
        free.resize(from: origin, to: target)
        locked.resize(from: origin, to: target, proportional: true)
        #expect(free.frame.size == CGSize(width: 100, height: 100))
        #expect(locked.frame.size == CGSize(width: 200, height: 100))
        #expect(free.frame.origin == origin && locked.frame.origin == origin)
    }

    @Test func reversedLinesKeepTheirDirectionAndStraightLinesStayFlat() {
        for shape in [PageShape.arrow, .line] {
            let start = CGPoint(x: 200, y: 200)
            for end in [CGPoint(x: 70, y: 140), CGPoint(x: 70, y: 270),
                        CGPoint(x: 300, y: 140), CGPoint(x: 200, y: 70), CGPoint(x: 70, y: 200)] {
                let line = PageObject.drawn(shape, from: start, to: end, color: 0, width: 3, filled: false)
                #expect(line.flipX == (end.x < start.x))
                #expect(line.flipY == (end.y < start.y))
                #expect(line.frame.width == abs(end.x - start.x))
                #expect(line.frame.height == abs(end.y - start.y))
            }
        }
    }
}
