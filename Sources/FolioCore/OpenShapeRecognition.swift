import CoreGraphics
import Foundation

extension ShapeRecognition {
    static func line(_ points: [CGPoint], pageSize: CGSize) -> Match? {
        let start = points[0], end = points[points.count - 1]
        let dx = end.x - start.x, dy = end.y - start.y
        let length = hypot(dx, dy)
        guard length >= 60 else { return nil }
        let tolerance = min(8, max(3.8, 0.053 * length))
        var squaredError: CGFloat = 0
        var furthest: CGFloat = 0
        for p in points {
            let x = p.x - start.x, y = p.y - start.y
            let along = (x * dx + y * dy) / length
            let error = (y * dx - x * dy) / length
            guard abs(error) <= tolerance, along <= length + tolerance,
                  along >= furthest - tolerance else { return nil }
            furthest = max(furthest, along)
            squaredError += error * error
        }
        guard squaredError <= CGFloat(points.count) * pow(tolerance * 0.58, 2) else { return nil }

        // Near a graph axis, align through the midpoint instead of shifting one end.
        var box = CGRect(x: start.x, y: start.y, width: dx, height: dy).standardized
        if abs(dx) < length * 0.055 { box = CGRect(x: box.midX, y: box.minY, width: 0, height: box.height) }
        if abs(dy) < length * 0.055 { box = CGRect(x: box.minX, y: box.midY, width: box.width, height: 0) }
        return Match(shape: .line, frame: pageFrame(box, in: pageSize), flipX: dx < 0, flipY: dy < 0)
    }

    static func sine(_ points: [CGPoint], pageSize: CGSize) -> Match? {
        guard points.count >= 12 else { return nil }
        let first = points[0], last = points[points.count - 1]
        let span = abs(last.x - first.x)
        guard span >= 90 else { return nil }

        // Sample uniformly along x so pausing at the crest doesn't change the fit.
        let ordered = first.x < last.x ? points : Array(points.reversed())
        let left = ordered[0].x
        let intervals = 80
        var values: [Double] = []
        var previous = ordered[0]
        for p in ordered.dropFirst() {
            guard p.x >= previous.x - min(9, span * 0.04) else { return nil }
            guard p.x > previous.x else { continue }
            while values.count <= intervals {
                let target = left + span * CGFloat(values.count) / CGFloat(intervals)
                if target > p.x { break }
                let t = (target - previous.x) / (p.x - previous.x)
                values.append(Double(previous.y + t * (p.y - previous.y)))
            }
            previous = p
        }
        guard values.count == intervals + 1,
              let low = values.min(), let high = values.max(), high - low >= 22 else { return nil }

        // At each frequency, fit an offset plus sine and cosine. Centering x
        // makes the sine orthogonal to both cosine and the constant offset.
        let n = Double(values.count)
        let mean = values.reduce(0, +) / n
        let centered = values.map { $0 - mean }
        let power = centered.reduce(0.0) { $0 + $1 * $1 }
        let maxCycles = min(8.0, Double(points.count) / 7, Double(span) / 40)
        var best = (power: 0.0, cycles: 0.0, offset: 0.0, amplitude: 0.0, phase: 0.0)
        for step in 24...Int(maxCycles * 32) {
            let cycles = Double(step) / 32
            let angle = Double.pi * cycles
            let increment = 2 * angle / Double(intervals)
            let ds = sin(increment), dc = cos(increment)
            var s = -sin(angle), c = cos(angle)
            var ys = 0.0, yc = 0.0, ss = 0.0, sumC = 0.0
            for y in centered {
                ys += y * s
                yc += y * c
                ss += s * s
                sumC += c
                (s, c) = (s * dc + c * ds, c * dc - s * ds)
            }
            let a = ys / ss
            let b = yc / (n - ss - sumC * sumC / n)
            let explained = a * ys + b * yc
            if explained > best.power {
                let phase = (atan2(b, a) - angle).remainder(dividingBy: 2 * .pi)
                best = (explained, cycles, mean - b * sumC / n, hypot(a, b), phase)
            }
        }

        // Fitting down to 3/4 of a cycle lets a stray arc choose the low
        // frequency limit. Only accept fits spanning almost a full period.
        let height = 2 * best.amplitude
        guard best.cycles >= 0.875, best.power > 0.91 * power, height >= 0.83 * (high - low),
              best.offset - low >= 0.75 * best.amplitude,
              high - best.offset >= 0.75 * best.amplitude else { return nil }
        var nearPeak = 0
        for (i, y) in values.enumerated() {
            let phase = best.phase + 2 * .pi * best.cycles * Double(i) / Double(intervals)
            let expected = best.offset + best.amplitude * sin(phase)
            guard abs(y - expected) <= 0.52 * best.amplitude else { return nil }
            if abs(y - (high + low) / 2) >= 0.37 * (high - low) { nearPeak += 1 }
        }
        guard nearPeak >= values.count / 3 else { return nil }
        let frame = CGRect(x: left, y: best.offset - best.amplitude, width: span, height: height)
        return Match(shape: .sine, frame: pageFrame(frame, in: pageSize), cycles: best.cycles, phase: best.phase)
    }
}
