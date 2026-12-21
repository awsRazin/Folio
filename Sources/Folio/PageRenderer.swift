import AppKit
import FolioCore

extension PageShape {
    var symbol: String {
        switch self {
        case .circle: return "circle"
        case .ellipse: return "oval"
        case .square: return "square"
        case .rectangle: return "rectangle"
        case .triangle: return "triangle"
        case .diamond: return "diamond"
        case .line: return "line.diagonal"
        case .arrow: return "arrow.up.right"
        case .star: return "star"
        case .sine: return "waveform.path"
        }
    }

    var defaultSize: CGSize {
        switch self {
        case .ellipse, .rectangle: return CGSize(width: 238, height: 142)
        case .line, .arrow: return CGSize(width: 194, height: 0)
        case .sine: return CGSize(width: 288, height: 100)
        default: return CGSize(width: 164, height: 164)
        }
    }

    func path(in object: PageObject) -> CGPath {
        let r = object.frame
        let path = CGMutablePath()
        if let vertices = object.vertices, vertices.count >= 3 {
            for (index, vertex) in vertices.enumerated() {
                let point = CGPoint(x: r.minX + vertex.x * r.width, y: r.minY + vertex.y * r.height)
                if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            path.closeSubpath()
            return path
        }
        switch self {
        case .sine:
            let cycles = max(0.1, min(32, object.waveCycles ?? 1.5))
            let samples = Int(ceil(cycles * 96))
            for i in 0...samples {
                let t = Double(i) / Double(samples)
                let wave = sin(2 * Double.pi * cycles * t + (object.wavePhase ?? .pi))
                let point = CGPoint(x: r.minX + r.width * t, y: r.midY + wave * r.height / 2)
                if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
        case .circle, .ellipse: path.addEllipse(in: r)
        case .square, .rectangle: path.addRect(r)
        case .triangle, .diamond:
            path.move(to: CGPoint(x: r.midX, y: r.minY))
            path.addLine(to: CGPoint(x: r.maxX, y: self == .triangle ? r.maxY : r.midY))
            if self == .diamond { path.addLine(to: CGPoint(x: r.midX, y: r.maxY)) }
            path.addLine(to: CGPoint(x: r.minX, y: self == .triangle ? r.maxY : r.midY))
            path.closeSubpath()
        case .star:
            for i in 0..<10 {
                let angle = CGFloat(i) * .pi / 5
                let size: CGFloat = i.isMultiple(of: 2) ? 0.5 : 0.226
                let point = CGPoint(x: r.midX + sin(angle) * r.width * size,
                                    y: r.midY - cos(angle) * r.height * size)
                if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            path.closeSubpath()
        case .line, .arrow:
            let (start, end) = object.endpoints
            path.move(to: start)
            path.addLine(to: end)
            if self == .arrow {
                let a = atan2(end.y - start.y, end.x - start.x)
                let head = min(max(18, object.width * 4.2), hypot(r.width, r.height) * 0.38)
                for sign: CGFloat in [-1, 1] {
                    let angle = a + 0.53 * sign
                    path.move(to: end)
                    path.addLine(to: CGPoint(x: end.x - head * cos(angle), y: end.y - head * sin(angle)))
                }
            }
        }
        return path
    }
}

extension PageObject {
    var endpoints: (CGPoint, CGPoint) {
        let start = CGPoint(x: flipX ? frame.maxX : frame.minX, y: flipY ? frame.maxY : frame.minY)
        let end = CGPoint(x: flipX ? frame.minX : frame.maxX, y: flipY ? frame.minY : frame.maxY)
        return (start, end)
    }

    var name: String {
        switch content {
        case .sticker(let value): return FolioSticker(rawValue: value)?.name ?? "Sticker"
        case .image: return "Image"
        case .shape(let shape): return shape.displayName
        case .text: return "Text"
        }
    }

    func contains(_ point: CGPoint, slop: CGFloat) -> Bool {
        guard let shape else { return frame.insetBy(dx: -slop, dy: -slop).contains(point) }
        let path = shape.path(in: self)
        return (shape.canFill && path.contains(point)) ||
            path.copy(strokingWithWidth: width + slop * 2,
                                         lineCap: .round, lineJoin: .round, miterLimit: 1).contains(point)
    }
}

/// Page objects sit below the ink, allowing annotations to be erased independently.
/// The same flipped paper coordinates are used for display, sticker insertion, and PDF.
final class PageRenderer {
    private let cache = NSCache<NSUUID, CGImage>()

    init() { cache.totalCostLimit = 64 * 1024 * 1024 }

    func paint(_ object: PageObject, in context: CGContext) {
        context.saveGState()
        defer { context.restoreGState() }
        let rect = object.frame
        switch object.content {
        case .text:
            CanvasText.paint(object, in: context)
        case .image(let data):
            let key = object.id as NSUUID
            let image: CGImage
            if let existing = cache.object(forKey: key) {
                image = existing
            } else {
                guard let source = CGImageSourceCreateWithData(data as CFData, nil),
                      let cg = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return }
                image = cg
                cache.setObject(cg, forKey: key, cost: cg.bytesPerRow * cg.height)
            }
            context.interpolationQuality = .high
            context.translateBy(x: rect.minX, y: rect.maxY)
            context.scaleBy(x: 1, y: -1)
            context.draw(image, in: CGRect(origin: .zero, size: rect.size))
        case .sticker(let value):
            FolioSticker(rawValue: value)?.draw(in: context, rect: rect)
        case .shape(let shape):
            let color = InkStroke(tool: .pen, color: object.color, width: object.width).inkColor
            context.setStrokeColor(color)
            context.setFillColor(color.copy(alpha: 0.22) ?? color)
            context.setLineWidth(object.width)
            context.setLineCap(.round)
            context.setLineJoin(.round)
            context.addPath(shape.path(in: object))
            context.drawPath(using: object.filled && shape.canFill ? .fillStroke : .stroke)
        }
    }
}
