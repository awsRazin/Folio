import CoreGraphics
import Foundation

extension ShapeRecognition {
    /// A long diagonal through a rectangle has a corner on each side. A
    /// triangle's longest edge has just one. Test the entire outline against
    /// the resulting sides, independent of the stroke's starting point.
    static func polygon(_ points: [CGPoint], outline: [CGPoint], bounds: CGRect, coverage: CGFloat,
                        pageSize: CGSize) -> Match? {
        func farthest(from origin: CGPoint) -> CGPoint {
            points.max { distance($0, origin) < distance($1, origin) }!
        }
        let a = farthest(from: points[0]), b = farthest(from: a)
        func cross(_ p: CGPoint) -> CGFloat {
            (p.x - a.x) * (b.y - a.y) - (p.y - a.y) * (b.x - a.x)
        }
        let c = points.max { cross($0) < cross($1) }!
        let d = points.min { cross($0) < cross($1) }!
        let area = bounds.width * bounds.height

        func local(_ p: CGPoint) -> CGPoint {
            CGPoint(x: (p.x - bounds.minX) / bounds.width, y: (p.y - bounds.minY) / bounds.height)
        }
        if coverage < 0.62, min(cross(c), -cross(d)) < 0.15 * area {
            let tip = cross(c) > -cross(d) ? c : d
            // Snap small differences at a right angle or level base.
            func snap(_ v: CGFloat) -> CGFloat {
                if v < 0.09 { return 0 }
                if v > 0.91 { return 1 }
                return abs(v - 0.5) < 0.05 ? 0.5 : v
            }
            let corners = [a, b, tip].map(local).map { CGPoint(x: snap($0.x), y: snap($0.y)) }
            guard fitsEdges(corners, outline: outline) else { return nil }
            return Match(shape: .triangle, frame: pageFrame(bounds, in: pageSize), vertices: corners)
        }

        // For a rotated rectangle, the diagonals bisect each other. Average
        // opposite sides and make the second perpendicular to the first.
        let short = min(bounds.width, bounds.height)
        guard min(cross(c), -cross(d)) > 0.14 * area,
              hypot(a.x + b.x - c.x - d.x, a.y + b.y - c.y - d.y) < 0.32 * short,
              fitsEdges([a, c, b, d].map(local), outline: outline) else { return nil }
        let u = CGPoint(x: (c.x - a.x + b.x - d.x) / 2, y: (c.y - a.y + b.y - d.y) / 2)
        let v = CGPoint(x: (d.x - a.x + b.x - c.x) / 2, y: (d.y - a.y + b.y - c.y) / 2)
        let w = hypot(u.x, u.y), h = hypot(v.x, v.y)
        guard min(w, h) >= 28, abs(u.x * v.x + u.y * v.y) < 0.24 * w * h else { return nil }
        let shape = max(w, h) <= 1.22 * min(w, h) ? PageShape.square : .rectangle
        let angle = atan2(u.y / w - v.x / h, u.x / w + v.y / h)
        let cosine = cos(angle), sine = sin(angle)
        if min(abs(cosine), abs(sine)) < 0.13 {
            return Match(shape: shape, frame: pageFrame(bounds, regular: shape.isRegular, in: pageSize))
        }

        let halfWidth = shape == .square ? (w + h) / 4 : w / 2
        let halfHeight = shape == .square ? halfWidth : h / 2
        let x = halfWidth * abs(cosine) + halfHeight * abs(sine)
        let y = halfWidth * abs(sine) + halfHeight * abs(cosine)
        let frame = CGRect(x: bounds.midX - x, y: bounds.midY - y, width: 2 * x, height: 2 * y)
        func corner(_ dx: CGFloat, _ dy: CGFloat) -> CGPoint {
            CGPoint(x: 0.5 + (dx * cosine - dy * sine) / (2 * x),
                    y: 0.5 + (dx * sine + dy * cosine) / (2 * y))
        }
        let corners = [corner(-halfWidth, -halfHeight), corner(halfWidth, -halfHeight),
                       corner(halfWidth, halfHeight), corner(-halfWidth, halfHeight)]
        return Match(shape: shape, frame: pageFrame(frame, in: pageSize), vertices: corners)
    }

    private static func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat {
        hypot(a.x - b.x, a.y - b.y)
    }

    private static func fitsEdges(_ corners: [CGPoint], outline: [CGPoint]) -> Bool {
        var sum: CGFloat = 0
        for sample in outline {
            let p = CGPoint(x: (sample.x + 1) / 2, y: (sample.y + 1) / 2)
            var error = CGFloat.infinity
            for index in corners.indices {
                let a = corners[index], b = corners[(index + 1) % corners.count]
                let dx = b.x - a.x, dy = b.y - a.y
                let squared = dx * dx + dy * dy
                guard squared > 0.005 else { return false }
                let t = max(0, min(1, ((p.x - a.x) * dx + (p.y - a.y) * dy) / squared))
                error = min(error, distance(p, CGPoint(x: a.x + dx * t, y: a.y + dy * t)))
            }
            guard error < 0.13 else { return false }
            sum += error * error
        }
        return sum < 0.055 * 0.055 * CGFloat(outline.count)
    }
}
