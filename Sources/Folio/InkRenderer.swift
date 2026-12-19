import AppKit
import FolioCore

extension InkStroke {
    var inkColor: CGColor {
        CGColor(srgbRed: CGFloat((color >> 16) & 255) / 255,
                green: CGFloat((color >> 8) & 255) / 255,
                blue: CGFloat(color & 255) / 255, alpha: tool == .highlighter ? 0.40 : 1)
    }
}

/// Keep the curves for completed strokes so a new pen movement only redraws
/// nearby marks. Rounded joins preserve the shape of short handwriting strokes.
struct InkPath {
    let stroke: InkStroke
    private(set) var bounds = CGRect.null
    private var runs: [(path: CGMutablePath, width: CGFloat)] = []

    init(_ stroke: InkStroke) {
        self.stroke = stroke
        guard stroke.count > 0 else { return }
        var previous = stroke[0]
        var cursor = previous.location
        var path = CGMutablePath()
        path.move(to: cursor)
        runs.append((path, previous.width))
        for i in 1..<stroke.count {
            let current = stroke[i]
            let midpoint = CGPoint(x: (previous.location.x + current.location.x) / 2,
                                   y: (previous.location.y + current.location.y) / 2)
            if let last = runs.last, abs(previous.width - last.width) > 0.15 {
                path = CGMutablePath()
                path.move(to: cursor)
                runs.append((path, previous.width))
            }
            path.addQuadCurve(to: midpoint, control: previous.location)
            previous = current
            cursor = midpoint
        }
        path.addLine(to: previous.location)
        for run in runs { bounds = bounds.union(run.path.boundingBox) }
        bounds = bounds.insetBy(dx: -stroke.width, dy: -stroke.width)
    }

    func paint(in context: CGContext) {
        guard stroke.count > 0 else { return }
        context.saveGState()
        defer { context.restoreGState() }
        if stroke.tool == .eraser { context.setBlendMode(.clear) }
        if stroke.tool == .highlighter { context.setBlendMode(.multiply) }
        if stroke.count == 1 {
            let dot = stroke[0]
            let r = dot.width / 2
            context.setFillColor(stroke.inkColor)
            context.fillEllipse(in: CGRect(x: dot.location.x - r, y: dot.location.y - r, width: 2*r, height: 2*r))
            return
        }
        context.setStrokeColor(stroke.inkColor)
        context.setLineJoin(.round)
        context.setLineCap(.round)
        for run in runs {
            context.setLineWidth(run.width)
            context.addPath(run.path)
            context.strokePath()
        }
    }
}

enum InkRenderer {
    static let pageBounds = CGRect(origin: .zero, size: InkPage.size)

    static func drawPaper(_ paper: InkPage.Paper, in context: CGContext) {
        context.setFillColor(CGColor(srgbRed: 1, green: 0.997, blue: 0.98, alpha: 1))
        context.fill(pageBounds)
        guard paper != .blank else { return }
        let rule = CGColor(srgbRed: 0.74, green: 0.81, blue: 0.86, alpha: 0.82)
        context.setStrokeColor(rule)
        context.setFillColor(rule)
        context.setLineWidth(0.85)
        let columns = stride(from: CGFloat(32), to: pageBounds.width, by: 32)
        let rows = stride(from: CGFloat(32), to: pageBounds.height, by: 32)
        for y in rows {
            if paper == .dots {
                for x in columns { context.fillEllipse(in: CGRect(x: x - 1.6, y: y - 1.6, width: 3.2, height: 3.2)) }
            } else {
                context.move(to: CGPoint(x: 0, y: y))
                context.addLine(to: CGPoint(x: pageBounds.width, y: y))
            }
        }
        if paper == .grid {
            for x in columns {
                context.move(to: CGPoint(x: x, y: 0))
                context.addLine(to: CGPoint(x: x, y: pageBounds.height))
            }
        }
        context.strokePath()
    }

    static func pdf(_ pages: [InkPage]) throws -> Data {
        let data = NSMutableData()
        var box = pageBounds
        guard !pages.isEmpty, let sink = CGDataConsumer(data: data),
              let pdf = CGContext(consumer: sink, mediaBox: &box, nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        // Flatten only the ink, so the eraser reveals the original paper on every PDF viewer.
        for page in pages {
            try autoreleasepool {
                guard let bitmap = CGContext(data: nil, width: Int(box.width) * 2, height: Int(box.height) * 2,
                                             bitsPerComponent: 8, bytesPerRow: 0,
                                             space: CGColorSpaceCreateDeviceRGB(),
                                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
                    throw CocoaError(.fileWriteUnknown)
                }
                bitmap.scaleBy(x: 2, y: 2)
                bitmap.translateBy(x: 0, y: box.height)
                bitmap.scaleBy(x: 1, y: -1)
                let renderer = PageRenderer()
                for item in page.objects { renderer.paint(item, in: bitmap) }
                bitmap.beginTransparencyLayer(auxiliaryInfo: nil)
                for stroke in page.strokes { InkPath(stroke).paint(in: bitmap) }
                bitmap.endTransparencyLayer()
                guard let image = bitmap.makeImage() else { throw CocoaError(.fileWriteUnknown) }
                pdf.beginPDFPage(nil)
                drawPaper(page.paper, in: pdf)
                pdf.draw(image, in: box)
                pdf.endPDFPage()
            }
        }
        pdf.closePDF()
        return data as Data
    }
}
