import AppKit
import ImageIO
import UniformTypeIdentifiers

enum FolioImage {
    static let maximumPixels = 1800

    static func normalized(_ image: NSImage) -> NSImage? {
        guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        let scale = min(1, CGFloat(maximumPixels) / CGFloat(max(cg.width, cg.height)))
        if scale == 1 { return makeImage(cg) }
        let w = max(1, Int(CGFloat(cg.width) * scale))
        let h = max(1, Int(CGFloat(cg.height) * scale))
        guard let context = bitmap(width: w, height: h) else { return nil }
        context.interpolationQuality = .high
        context.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        return context.makeImage().map(makeImage)
    }

    private static func makeImage(_ cg: CGImage) -> NSImage {
        NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
    }

    static func load(_ url: URL) -> NSImage? {
        guard url.isFileURL, let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maximumPixels,
            kCGImageSourceShouldCacheImmediately: true
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary).map(makeImage)
    }

    static func encoded(_ image: NSImage) -> Data? {
        guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        let rep = NSBitmapImageRep(cgImage: cg)
        if !rep.hasAlpha {
            return rep.representation(using: .jpeg, properties: [.compressionFactor: 0.9])
        }
        return rep.representation(using: .png, properties: [:])
    }

    static func read(_ pasteboard: NSPasteboard) -> NSImage? {
        if let urls = pasteboard.readObjects(forClasses: [NSURL.self],
                                            options: [.urlReadingFileURLsOnly: true]) as? [URL],
           let url = urls.first, let image = load(url) { return image }
        return NSImage(pasteboard: pasteboard).flatMap(normalized)
    }

    @MainActor static func choose(onPick: (NSImage) -> Void, error: (String) -> Void) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Insert"
        panel.title = "Insert Image"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        if let image = load(url) { onPick(image) }
        else { error("Folio couldn’t read this image. Try a PNG, JPEG, or HEIC file.") }
    }

    static func bitmap(width: Int, height: Int) -> CGContext? {
        CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    }

    static func artwork(size: CGSize, draw: (CGContext, CGRect) -> Void) -> NSImage? {
        guard let context = bitmap(width: Int(size.width) * 3, height: Int(size.height) * 3) else { return nil }
        context.translateBy(x: 0, y: size.height * 3)
        context.scaleBy(x: 3, y: -3)
        draw(context, CGRect(origin: .zero, size: size))
        guard let image = context.makeImage() else { return nil }
        return NSImage(cgImage: image, size: size)
    }
}
