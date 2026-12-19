import CoreGraphics
import FolioCore
import Foundation
import Testing

struct ShapeRecognitionTests {
    private func stroke(_ points: [(CGFloat, CGFloat)], tool: InkStroke.Tool = .pen) -> InkStroke {
        var ink = InkStroke(tool: tool, color: 0x24282E, width: 3)
        for (x, y) in points { ink.append(CGPoint(x: x, y: y)) }
        return ink
    }

    // Start away from an axis and speed up as the pen moves around the curve.
    private func oval(_ width: CGFloat, _ height: CGFloat, samples: Int = 64,
                      turns: CGFloat = 1, noise: CGFloat = 0) -> [(CGFloat, CGFloat)] {
        (0...samples).map { i in
            let t = CGFloat(i) / CGFloat(samples)
            let angle = 0.35 + 2 * CGFloat.pi * turns * t * t
            let x = 200 + cos(angle) * width / 2 + noise * sin(CGFloat(i) * 3.4)
            let y = 175 + sin(angle) * height / 2 + noise * cos(CGFloat(i) * 1.2)
            return (x, y)
        }
    }

    @Test func noisyAlmostClosedCircleSnapsInEitherDirection() throws {
        let points = oval(144, 130, samples: 68, turns: 0.95, noise: 2.4)
        for path in [points, Array(points.reversed())] {
            let match = try #require(ShapeRecognition.recognize(stroke(path)))
            #expect(match.shape == .circle)
            #expect(match.frame.width == match.frame.height)
            #expect(abs(match.frame.width - 137) < 7)
            #expect(abs(match.frame.midX - 200) < 4)
            #expect(abs(match.frame.midY - 175) < 4)
        }
    }

    @Test func sparseAndDenseEllipsesKeepTheirAspect() throws {
        for count in [18, 42, 170] {
            let points = oval(220, 96, samples: count, noise: 0.6)
            let match = try #require(ShapeRecognition.recognize(stroke(points)))
            #expect(match.shape == .ellipse)
            #expect(abs(match.frame.width - 220) < 10)
            #expect(abs(match.frame.height - 96) < 6)
        }
    }

    @Test func ignoresShortOverlapPastTheStartingPoint() {
        for turns: CGFloat in [1.08, 1.16, 1.24] {
            let loop = oval(140, 147, samples: 97, turns: turns, noise: 1.2)
            #expect(ShapeRecognition.recognize(stroke(loop))?.shape == .circle)
        }
    }

    @Test func wobblySquareWithUnevenCornersAndRepeatedSamples() throws {
        var points: [(CGFloat, CGFloat)] = [(69, 18), (22, 20), (20, 62), (23, 124), (33, 129)]
        points += Array(repeating: (33, 129), count: 100)
        points += [(118, 126), (122, 116), (125, 74), (119, 26), (110, 22), (78, 21)]
        let match = try #require(ShapeRecognition.recognize(stroke(points)))
        #expect(match.shape == .square)
        #expect(match.frame.width == match.frame.height)
        #expect(match.frame.width == 108)
    }

    @Test func sparseRectangleAndOtherPolygons() throws {
        let rectangle = stroke([(100, 100), (290, 103), (290, 165), (95, 161), (102, 107)])
        let found = try #require(ShapeRecognition.recognize(rectangle))
        #expect(found.shape == .rectangle)
        #expect(found.frame == CGRect(x: 95, y: 100, width: 195, height: 65))
        let triangle = stroke([(210, 45), (120, 202), (304, 197), (214, 43)])
        #expect(ShapeRecognition.recognize(triangle)?.shape == .triangle)
        let diamond = stroke([(120, 45), (60, 98), (121, 157), (184, 100), (120, 45)])
        #expect(ShapeRecognition.recognize(diamond)?.shape == .diamond)
    }

    @Test func edgeCorrectionPreservesSquareAndCircleProportions() throws {
        let square = stroke([(-8, -3), (82, -3), (82, 97), (-8, 97), (-8, -3)])
        let box = try #require(ShapeRecognition.recognize(square))
        #expect(box.frame == CGRect(x: 0, y: 0, width: 95, height: 95))
        let circle = stroke(oval(110, 108).map { ($0.0 + 620, $0.1 + 905) })
        let round = try #require(ShapeRecognition.recognize(circle))
        #expect(round.shape == .circle)
        #expect(round.frame.width == round.frame.height)
        #expect(round.frame.maxX == InkPage.size.width)
        #expect(round.frame.maxY == InkPage.size.height)
    }

    @Test func leavesHandwritingScribblesAndOpenShapesAlone() {
        let examples: [[(CGFloat, CGFloat)]] = [
            [], [(1, 1)], [(0, 0), (130, 130)],
            oval(19, 28), oval(96, 80, turns: 0.76), oval(112, 112, turns: 2),
            [(0, 0), (100, 0), (100, 100), (0, 100)],
            [(25, 25), (105, 105), (105, 26), (24, 104), (25, 25)],
            [(50, 50), (156, 50), (183, 152), (80, 110), (152, 74), (42, 170), (49, 51)],
            [(10, 10), (38, 99), (68, 12), (104, 102), (130, 12), (9, 10)]
        ]
        for points in examples {
            #expect(ShapeRecognition.recognize(stroke(points)) == nil)
        }
        for tool in [InkStroke.Tool.eraser, .highlighter] {
            #expect(ShapeRecognition.recognize(stroke(oval(180, 180), tool: tool)) == nil)
        }
    }
}
