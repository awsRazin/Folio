import CoreGraphics
import Foundation

/// Fits a single pen stroke. Ambiguous strokes stay editable as ink.
public enum ShapeRecognition {
    public struct Match {
        public let shape: PageShape
        public let frame: CGRect
        var flipX = false
        var flipY = false
        var vertices: [CGPoint]?
        var cycles: Double?
        var phase: Double?

        public func makeObject(for stroke: InkStroke) -> PageObject {
            var result = PageObject(.shape(shape), frame: frame, color: stroke.color,
                                    width: stroke.width, flipX: flipX, flipY: flipY)
            result.vertices = vertices
            result.waveCycles = cycles
            result.wavePhase = phase
            return result
        }
    }

    public static func recognize(_ stroke: InkStroke, pageSize: CGSize = InkPage.size) -> Match? {
        guard stroke.tool == .pen, stroke.count >= 2 else { return nil }
        let raw = (0..<stroke.count).map { stroke[$0].location }
        if let segment = line(raw, pageSize: pageSize) { return segment }
        guard raw.count >= 4 else { return nil }
        if let wave = sine(raw, pageSize: pageSize) { return wave }
        let points = closedLoop(raw)
        let bounds = points.reduce(CGRect.null) { $0.union(CGRect(origin: $1, size: .zero)) }
        let short = min(bounds.width, bounds.height)
        let long = max(bounds.width, bounds.height)
        let start = points[0], end = points[points.count - 1]
        // A line of ruled paper is 32 points high. Leave letter-sized loops alone.
        guard short >= 34, long <= 9 * short,
              hypot(end.x - start.x, end.y - start.y) <= min(long * 0.3, short * 0.45),
              CGRect(origin: .zero, size: pageSize).contains(CGPoint(x: bounds.midX, y: bounds.midY)),
              let outline = resample(points, in: bounds) else { return nil }

        // Shoelace area, also accumulated without cancellation to detect backtracking.
        var signed: CGFloat = 0, swept: CGFloat = 0
        var previous = outline[outline.count - 1]
        for point in outline {
            let cross = point.x * previous.y - previous.x * point.y
            signed += cross
            swept += abs(cross)
            previous = point
        }
        let coverage = abs(signed) / 8 // twice the area of the normalized 2 × 2 box
        guard abs(signed) >= 0.78 * swept, (0.18...1.06).contains(coverage) else { return nil }

        // Compare distances to each candidate boundary, including the edges
        // between sampled corners. Limit both typical error and isolated detours.
        func fits(_ distance: (CGPoint) -> CGFloat, within tolerance: CGFloat) -> Bool {
            var sum: CGFloat = 0
            for point in outline {
                let error = distance(point)
                guard abs(error) < 2.4 * tolerance else { return false }
                sum += error * error
            }
            return sum < CGFloat(outline.count) * tolerance * tolerance
        }

        let regular = long <= short * 1.22
        let shape: PageShape
        if coverage >= 0.70,
           Set(outline.filter { abs($0.x) + abs($0.y) > 1.56 }.map {
               ($0.x > 0 ? 1 : 0) + ($0.y > 0 ? 2 : 0)
           }).count >= 3,
           fits({ max(abs($0.x), abs($0.y)) - 1 }, within: 0.16) {
            shape = regular ? .square : .rectangle
        } else if coverage < 0.62, fits({ abs($0.x) + abs($0.y) - 1 }, within: 0.11) {
            shape = .diamond
        } else if let polygon = polygon(points, outline: outline, bounds: bounds, coverage: coverage,
                                        pageSize: pageSize) {
            return polygon
        } else if (0.59...0.90).contains(coverage), points.count >= 7,
                  fits({ hypot($0.x, $0.y) - 1 }, within: 0.14) {
            shape = regular ? .circle : .ellipse
        } else {
            return nil
        }

        return Match(shape: shape, frame: pageFrame(bounds, regular: shape.isRegular, in: pageSize))
    }

    static func pageFrame(_ bounds: CGRect, regular: Bool = false, in page: CGSize) -> CGRect {
        let side = min((bounds.width + bounds.height) / 2, page.width, page.height)
        let width = regular ? side : min(bounds.width, page.width)
        let height = regular ? side : min(bounds.height, page.height)
        let x = max(0, min(bounds.midX - width / 2, page.width - width))
        let y = max(0, min(bounds.midY - height / 2, page.height - height))
        return CGRect(x: x, y: y, width: width, height: height)
    }

    /// A pen often crosses its starting arc and travels a little farther. Look for
    /// that intersection near the ends, keeping at least 74% of the path. Sample
    /// by traveled distance so the search stays bounded even for long strokes.
    private static func closedLoop(_ points: [CGPoint]) -> [CGPoint] {
        guard points.count >= 5 else { return points }
        var distances: [CGFloat] = [0]
        for (p, q) in zip(points, points.dropFirst()) {
            distances.append(distances.last! + hypot(q.x - p.x, q.y - p.y))
        }
        let length = distances.last!
        guard length > 100,
              hypot(points.last!.x - points[0].x, points.last!.y - points[0].y) > length * 0.03 else { return points }
        var candidates: [Int] = []
        for i in points.indices where distances[i] < 0.26 * length || distances[i] > 0.74 * length {
            if let last = candidates.last, distances[i] - distances[last] < length / 240 { continue }
            candidates.append(i)
        }
        var bestGap = length * 0.022
        var match: ClosedRange<Int>?
        for i in candidates where distances[i] < length * 0.26 {
            for j in candidates.reversed() {
                guard distances[j] - distances[i] >= length * 0.74 else { break }
                let gap = hypot(points[j].x - points[i].x, points[j].y - points[i].y)
                if gap < bestGap { bestGap = gap; match = i...j }
            }
        }
        guard let match, match.count >= 4 else { return points }
        return Array(points[match])
    }

    /// Sample at even distances in a unit box so a slow corner or a fast edge
    /// carries the same weight regardless of the tablet's event rate.
    private static func resample(_ points: [CGPoint], in box: CGRect) -> [CGPoint]? {
        func normalized(_ point: CGPoint) -> CGPoint {
            CGPoint(x: 2 * (point.x - box.midX) / box.width, y: 2 * (point.y - box.midY) / box.height)
        }
        var result: [CGPoint] = []
        var previous = normalized(points[0])
        var offset: CGFloat = 0
        for index in 1...points.count {
            let next = normalized(points[index % points.count])
            let dx = next.x - previous.x, dy = next.y - previous.y
            let length = hypot(dx, dy)
            while offset < length {
                // A unit square needs 80 samples. A much longer path is a scribble.
                guard result.count < 145 else { return nil }
                result.append(CGPoint(x: previous.x + dx * offset / length, y: previous.y + dy * offset / length))
                offset += 0.1
            }
            offset -= length
            previous = next
        }
        return result.isEmpty ? nil : result
    }
}
