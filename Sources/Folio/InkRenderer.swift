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
    private let runs: [(path: CGPath, width: CGFloat)]
    private let masks: [InkPath]

    init(_ stroke: InkStroke) {
        self.stroke = stroke
        runs = stroke.runs
        masks = stroke.eraserMasks?.map(InkPath.init) ?? []
        if stroke.count == 1 { bounds = CGRect(origin: stroke[0].location, size: .zero) }
        for run in runs { bounds = bounds.union(run.path.boundingBox) }
        bounds = bounds.insetBy(dx: -stroke.width, dy: -stroke.width)
    }

    func paint(in context: CGContext) {
        guard stroke.count > 0 else { return }
        context.saveGState()
        defer { context.restoreGState() }
        if stroke.tool == .eraser { context.setBlendMode(.clear) }
        if stroke.tool == .highlighter { context.setBlendMode(.multiply) }
        // Once a stroke has been moved, cuts from its original location only
        // erase its own layer, leaving the ink at the destination intact.
        if !masks.isEmpty { context.beginTransparencyLayer(in: bounds, auxiliaryInfo: nil) }
        defer {
            if !masks.isEmpty {
                for mask in masks { mask.paint(in: context) }
                context.endTransparencyLayer()
            }
        }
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

    static func pdf(_ pages: [InkPage], pdfURL: ((UUID) -> URL)? = nil) throws -> Data {
        let data = NSMutableData()
        var box = pageBounds
        guard !pages.isEmpty, let sink = CGDataConsumer(data: data),
              let pdf = CGContext(consumer: sink, mediaBox: &box, nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        var previous: PDFBackdrop?
        for page in pages {
            try autoreleasepool {
                let canvas = page.canvasSize
                let output = page.pdf?.size ?? canvas
                guard output.width.isFinite, output.height.isFinite, output.width > 0, output.height > 0 else {
                    throw CocoaError(.fileReadCorruptFile)
                }
                var media = CGRect(origin: .zero, size: output)
                let bounds = Data(bytes: &media, count: MemoryLayout<CGRect>.size)
                pdf.beginPDFPage([kCGPDFContextMediaBox: bounds] as CFDictionary)
                defer { pdf.endPDFPage() }
                if let reference = page.pdf {
                    guard let url = pdfURL?(reference.documentID) else {
                        throw PDFBackdrop.Unavailable(reference: reference)
                    }
                    let background = try PDFBackdrop(url: url, reference: reference, reusing: previous)
                    background.drawPage(in: pdf, size: output)
                    previous = background
                } else {
                    drawPaper(page.paper, in: pdf)
                }
                pdf.scaleBy(x: output.width / canvas.width, y: output.height / canvas.height)
                try drawAnnotations(page, in: pdf)
            }
        }
        pdf.closePDF()
        return data as Data
    }

    private static func drawAnnotations(_ page: InkPage, in pdf: CGContext) throws {
        guard !page.objects.isEmpty || !page.strokes.isEmpty else { return }
        let canvas = page.canvasSize
        let hasCuts = page.strokes.contains { $0.tool == .eraser || $0.eraserMasks != nil }
        pdf.saveGState()
        pdf.translateBy(x: 0, y: canvas.height)
        pdf.scaleBy(x: 1, y: -1)
        let renderer = PageRenderer()
        for item in page.objects { renderer.paint(item, in: pdf) }
        if !hasCuts {
            for stroke in page.strokes { InkPath(stroke).paint(in: pdf) }
        }
        pdf.restoreGState()
        guard hasCuts else { return }

        // PDF has no clear blend mode. Only flatten ink with eraser cuts,
        // leaving the PDF text, Folio labels and shapes as vector content.
        let width = Int(ceil(canvas.width * 2)), height = Int(ceil(canvas.height * 2))
        guard let bitmap = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                     bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                     bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
            throw CocoaError(.fileWriteUnknown)
        }
        bitmap.scaleBy(x: CGFloat(width) / canvas.width, y: CGFloat(height) / canvas.height)
        bitmap.translateBy(x: 0, y: canvas.height)
        bitmap.scaleBy(x: 1, y: -1)
        for stroke in page.strokes { InkPath(stroke).paint(in: bitmap) }
        guard let image = bitmap.makeImage() else { throw CocoaError(.fileWriteUnknown) }
        pdf.draw(image, in: CGRect(origin: .zero, size: canvas))
    }
}
