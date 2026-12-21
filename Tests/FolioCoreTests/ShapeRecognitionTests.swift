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
            [], [(1, 1)], [(0, 0), (18, 18)],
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

    @Test func longStraightStrokesKeepDirectionAndSnapNearAxes() throws {
        let diagonal = stroke([(10, 160), (140, 30)])
        let object = try #require(ShapeRecognition.recognize(diagonal)?.makeObject(for: diagonal))
        #expect(object.shape == .line)
        #expect(!object.flipX && object.flipY)
        #expect(object.frame == CGRect(x: 10, y: 30, width: 130, height: 130))
        #expect(object.color == diagonal.color && object.width == diagonal.width)
        let horizontal = stroke([(305, 64), (240, 66), (200, 62), (50, 61)])
        let axis = try #require(ShapeRecognition.recognize(horizontal)?.makeObject(for: horizontal))
        #expect(axis.frame.height == 0 && axis.frame.midY == 62.5 && axis.flipX)
        let vertical = stroke([(100, 100), (102, 131), (100, 183), (103, 204)])
        #expect(ShapeRecognition.recognize(vertical)?.frame.width == 0)
        #expect(ShapeRecognition.recognize(stroke([(1, 1), (150, 1), (93, 2)])) == nil)
        #expect(ShapeRecognition.recognize(stroke([(1, 1), (70, 29), (160, 0)])) == nil)
    }

    @Test func triangleVerticesPreserveRightAnglesAndDifferentOrientations() throws {
        let right = stroke([(20, 32), (24, 183), (214, 187), (101, 92), (33, 38)])
        let found = try #require(ShapeRecognition.recognize(right)?.makeObject(for: right))
        #expect(found.shape == .triangle)
        let vertices = try #require(found.vertices)
        #expect(vertices.contains(.zero))
        #expect(vertices.contains(CGPoint(x: 0, y: 1)))
        #expect(vertices.contains(CGPoint(x: 1, y: 1)))
        let inverted = stroke([(50, 50), (285, 47), (194, 196), (48, 54)])
        let triangle = try #require(ShapeRecognition.recognize(inverted)?.makeObject(for: inverted))
        #expect(triangle.shape == .triangle)
        #expect(triangle.vertices?.filter { $0.y == 0 }.count == 2)
    }

    @Test func tiltedRectangleKeepsFourPerpendicularEdges() throws {
        let pen = stroke([(70, 80), (272, 160), (235, 250), (31, 170), (68, 85)])
        let object = try #require(ShapeRecognition.recognize(pen)?.makeObject(for: pen))
        #expect(object.shape == .rectangle)
        let vertices = try #require(object.vertices).map { p in
            CGPoint(x: p.x * object.frame.width, y: p.y * object.frame.height)
        }
        #expect(vertices.count == 4)
        let dx = (vertices[0].x - vertices[1].x) * (vertices[2].x - vertices[1].x)
        let dy = (vertices[0].y - vertices[1].y) * (vertices[2].y - vertices[1].y)
        #expect(abs(dx + dy) < 0.01)
    }

    @Test func overlappingAndNearlyClosedPolygons() {
        let triangle = stroke([(34, 60), (122, 195), (207, 60), (32, 58), (79, 128)])
        #expect(ShapeRecognition.recognize(triangle)?.shape == .triangle)
        let rectangle = stroke([(60, 83), (59, 145), (330, 142), (329, 81), (61, 82), (62, 119)])
        #expect(ShapeRecognition.recognize(rectangle)?.shape == .rectangle)
        let gap = stroke([(182, 54), (326, 50), (327, 167), (53, 172), (51, 52), (135, 51)])
        #expect(ShapeRecognition.recognize(gap)?.shape == .rectangle)
    }

    @Test func sineWavePreservesPeriodAndPhaseInEitherDirection() throws {
        for cycles in [1.0, 1.5, 2.25, 4.0] {
            let path: [(CGFloat, CGFloat)] = (0...120).map { i in
                let t = pow(Double(i)/120, 1.4)
                let y = 160 + 46 * sin(2 * Double.pi * cycles * t + 0.4)
                return (CGFloat(10 + t * 400), CGFloat(y + 2 * cos(Double(i))))
            }
            for input in [path, Array(path.reversed())] {
                let pen = stroke(input)
                let object = try #require(ShapeRecognition.recognize(pen)?.makeObject(for: pen))
                #expect(object.shape == .sine)
                #expect(abs(object.frame.midY - 160) < 3)
                #expect(abs(object.frame.height - 92) < 7)
                let frequency = try #require(object.waveCycles)
                let phase = try #require(object.wavePhase)
                #expect(abs(frequency - cycles) < 0.05)
                #expect(abs(phase - 0.4) < 0.18)
            }
        }
    }

    @Test func unevenCrestsAndPausesStillFormAWave() throws {
        let drawing = stroke([
            (10, 121), (20, 99), (35, 80), (46, 74), (53, 73), (53, 73),
            (66, 87), (79, 114), (93, 144), (111, 160), (119, 161),
            (132, 154), (147, 128), (165, 93), (179, 80), (189, 77),
            (201, 82), (213, 99), (222, 120), (235, 145), (251, 163),
            (262, 166), (273, 158), (288, 136), (295, 120)
        ])
        let wave = try #require(ShapeRecognition.recognize(drawing)?.makeObject(for: drawing))
        #expect(wave.shape == .sine)
        #expect(abs((wave.waveCycles ?? 0) - 2) < 0.1)
    }

    @Test func smallRipplesArcsAndSharpZigzagsStayInk() {
        let ripple: [(CGFloat, CGFloat)] = (0...100).map { i in
            (CGFloat(i * 3), 200 + 7 * sin(CGFloat(i) * .pi / 25))
        }
        let zigzag: [(CGFloat, CGFloat)] = (0...100).map { (i: Int) in
            let y = 100 + abs(i % 50 - 25) * 3
            return (CGFloat(i * 3), CGFloat(y))
        }
        let arc: [(CGFloat, CGFloat)] = (0...50).map { i in
            (CGFloat(i * 5), 200 + 55 * sin(CGFloat(i) * .pi / 50))
        }
        #expect(ShapeRecognition.recognize(stroke(ripple)) == nil)
        #expect(ShapeRecognition.recognize(stroke(arc)) == nil)
        #expect(ShapeRecognition.recognize(stroke(zigzag)) == nil)
    }
}
