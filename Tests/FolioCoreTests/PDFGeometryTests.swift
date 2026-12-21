import CoreGraphics
import FolioCore
import Foundation
import Testing

struct PDFGeometryTests {
    private func page(_ width: CGFloat, _ height: CGFloat) -> InkPage {
        let pdf = PDFPageReference(documentID: UUID(), fileName: "Lecture.pdf", pageNumber: 1,
                                   size: CGSize(width: width, height: height))
        return InkPage(paper: .blank, pdf: pdf)
    }

    private func stroke(_ points: [(CGFloat, CGFloat)]) -> InkStroke {
        var result = InkStroke(tool: .pen, color: 0, width: 4)
        for (x, y) in points { result.append(CGPoint(x: x, y: y)) }
        return result
    }

    @Test func annotationsUseFullLandscapeWidthAndStopAtSlideBottom() {
        var slide = page(1600, 900)
        let size = slide.canvasSize
        let box = PageObject.drawn(.square, from: CGPoint(x: 950, y: 550), to: CGPoint(x: 1100, y: 600),
                                   color: 0, width: 4, filled: false, pageSize: size)
        #expect(box.frame == CGRect(x: 950, y: 550, width: 80, height: 80))
        slide.objects = [box]
        slide.strokes = [stroke([(960, 550), (1040, 560)])]
        let selection = DrawingSelection.marquee(CGRect(origin: .zero, size: size), in: slide)
        #expect(selection == DrawingSelection(objectIDs: [box.id], strokes: [0]))
        selection.move(by: CGPoint(x: 300, y: 500), in: &slide)
        let bounds = selection.bounds(in: slide)
        #expect(bounds.maxX == size.width)
        #expect(bounds.maxY == size.height)
        let copied = selection.duplicate(in: &slide)
        #expect(copied.bounds(in: slide) == bounds.offsetBy(dx: -28, dy: -28))
    }

    @Test func shapesRemainAlignedInRightMarginAndOnTallPages() throws {
        let landscape = page(1600, 900).canvasSize
        let triangle = stroke([(900, 360), (900, 510), (1090, 510), (900, 360)])
        let match = try #require(ShapeRecognition.recognize(triangle, pageSize: landscape))
        #expect(match.shape == .triangle)
        #expect(match.frame == CGRect(x: 900, y: 360, width: 190, height: 150))
        let portrait = page(1200, 2400).canvasSize
        let line = stroke([(420, 1440), (730, 1440)])
        let segment = try #require(ShapeRecognition.recognize(line, pageSize: portrait))
        #expect(segment.frame == CGRect(x: 420, y: 1440, width: 310, height: 0))
        let points: [(CGFloat, CGFloat)] = (0...80).map { i in
            let angle = CGFloat(i) * CGFloat.pi / 20
            return (CGFloat(150 + 6 * i), 1430 + 45 * sin(angle))
        }
        let wave = try #require(ShapeRecognition.recognize(stroke(points), pageSize: portrait))
        #expect(wave.shape == .sine)
        #expect(abs(wave.frame.midY - 1430) < 1)
    }

    @Test func resizeAndPlacementRespectNarrowPageEdges() {
        let size = page(600, 2400).canvasSize
        var photo = PageObject(.image(Data()), frame: CGRect(x: 0, y: 0, width: 640, height: 320))
        photo.move(to: CGPoint(x: 300, y: 1500), pageSize: size)
        #expect(photo.frame.width == size.width)
        #expect(photo.frame.height == size.width / 2)
        #expect(photo.frame.maxY == size.height)
        var box = PageObject(.shape(.rectangle), frame: CGRect(x: 160, y: 1300, width: 60, height: 60))
        box.resize(from: box.frame.origin, to: CGPoint(x: 2200, y: 2200), pageSize: size)
        #expect(box.frame.maxX == size.width)
        #expect(box.frame.maxY == size.height)
    }
}
