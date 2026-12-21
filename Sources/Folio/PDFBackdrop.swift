import PDFKit
import FolioCore

/// The original page is always separate from Folio's erasable ink. PDFPage
/// holds a weak reference to its document, so keep both alive while drawing.
final class PDFBackdrop {
    private let document: PDFDocument
    private let page: PDFPage
    private let url: URL
    private let size: CGSize
    private var cache: CGImage?

    struct Unavailable: LocalizedError {
        let reference: PDFPageReference

        var errorDescription: String? {
            "Couldn’t open page \(reference.pageNumber) of “\(reference.fileName)”."
        }
    }

    init(url: URL, reference: PDFPageReference, reusing previous: PDFBackdrop? = nil) throws {
        let source = previous?.url == url ? previous?.document : PDFDocument(url: url)
        guard let source, !source.isLocked, reference.pageNumber > 0,
              reference.pageNumber <= source.pageCount,
              let page = source.page(at: reference.pageNumber - 1) else {
            throw Unavailable(reference: reference)
        }
        let crop = page.bounds(for: .cropBox)
        let swapped = !page.rotation.isMultiple(of: 180)
        let size = swapped ? CGSize(width: crop.height, height: crop.width) : crop.size
        guard size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0 else {
            throw Unavailable(reference: reference)
        }
        self.document = source
        self.page = page
        self.url = url
        self.size = size
        page.displaysAnnotations = true
    }

    /// Both the display cache and PDF export use an upright Quartz context.
    /// PDFKit applies the CropBox origin, page rotation and source annotations.
    func drawPage(in context: CGContext, size target: CGSize) {
        context.saveGState()
        defer { context.restoreGState() }
        let rect = CGRect(origin: .zero, size: target)
        context.clip(to: rect)
        context.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
        context.fill(rect)
        context.scaleBy(x: target.width / size.width, y: target.height / size.height)
        page.draw(with: .cropBox, to: context)
    }

    /// In the flipped canvas, reuse the same page image for every pen sample.
    /// Bound the cache to about 48 MB even with high zoom on a Retina display.
    func paint(in context: CGContext, size: CGSize, pixelScale: CGFloat) {
        guard size.width > 0, size.height > 0 else { return }
        let scale = min(max(0.5, pixelScale), 8192 / max(size.width, size.height),
                        sqrt(12_000_000 / (size.width * size.height)))
        let width = max(1, Int(ceil(size.width * scale)))
        let height = max(1, Int(ceil(size.height * scale)))
        if cache?.width != width || cache?.height != height {
            cache = nil
            if let bitmap = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) {
                drawPage(in: bitmap, size: CGSize(width: width, height: height))
                cache = bitmap.makeImage()
            }
        }
        context.saveGState()
        defer { context.restoreGState() }
        context.translateBy(x: 0, y: size.height)
        context.scaleBy(x: 1, y: -1)
        if let cache {
            context.interpolationQuality = .high
            context.draw(cache, in: CGRect(origin: .zero, size: size))
        } else {
            drawPage(in: context, size: size)
        }
    }
}
