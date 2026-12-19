// From the project root: swift Artwork/DrawIcon.swift
import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

let space = CGColorSpace(name: CGColorSpace.sRGB)!

func color(_ rgb: Int, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: space, components: [
        CGFloat((rgb >> 16) & 255) / 255,
        CGFloat((rgb >> 8) & 255) / 255,
        CGFloat(rgb & 255) / 255,
        alpha
    ])!
}

func rounded(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ radius: CGFloat) -> CGPath {
    CGPath(roundedRect: CGRect(x: x, y: y, width: width, height: height),
           cornerWidth: radius, cornerHeight: radius, transform: nil)
}

func outline() -> CGPath {
    let p = CGMutablePath()
    p.move(to: CGPoint(x: 512, y: 100))
    var rotation = CGAffineTransform.identity
    for _ in 0..<4 {
        p.addLine(to: CGPoint(x: 628, y: 100), transform: rotation)
        p.addCurve(to: CGPoint(x: 859, y: 165),
                   control1: CGPoint(x: 750, y: 100), control2: CGPoint(x: 811, y: 117), transform: rotation)
        p.addCurve(to: CGPoint(x: 924, y: 396),
                   control1: CGPoint(x: 907, y: 213), control2: CGPoint(x: 924, y: 274), transform: rotation)
        p.addLine(to: CGPoint(x: 924, y: 512), transform: rotation)
        rotation = rotation.concatenating(CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: 1024, ty: 0))
    }
    p.closeSubpath()
    return p
}

func draw(size: Int) -> CGImage {
    let scale = CGFloat(size) / 1024
    let c = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                      space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.translateBy(x: 0, y: CGFloat(size))
    c.scaleBy(x: scale, y: -scale)

    func fill(_ path: CGPath, _ paint: CGColor) {
        c.addPath(path)
        c.setFillColor(paint)
        c.fillPath()
    }

    func shade(_ path: CGPath, _ colors: [CGColor], from x: CGFloat, _ y: CGFloat, to endX: CGFloat, _ endY: CGFloat) {
        c.saveGState()
        c.addPath(path)
        c.clip()
        c.drawLinearGradient(CGGradient(colorsSpace: space, colors: colors as CFArray, locations: nil)!,
                             start: CGPoint(x: x, y: y), end: CGPoint(x: endX, y: endY),
                             options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        c.restoreGState()
    }

    func shadow(_ path: CGPath, color ink: CGColor, down offset: CGFloat, blur: CGFloat) {
        c.saveGState()
        c.setShadow(offset: CGSize(width: 0, height: -offset * scale), blur: blur * scale, color: ink)
        fill(path, ink.copy(alpha: 1)!)
        c.restoreGState()
    }

    let tile = outline()
    shadow(tile, color: color(0x2F150A, 0.23), down: 11, blur: 16)
    shade(tile, [color(0xFF9B63), color(0xE6683C), color(0xBF432D), color(0xA42E24)],
          from: 312, 100, to: 630, 969)
    c.addPath(tile)
    c.clip()
    c.addPath(tile)
    c.setStrokeColor(color(0xFFE0CB, 0.28))
    c.setLineWidth(8)
    c.strokePath()

    func rotate(_ degrees: CGFloat) {
        c.translateBy(x: 512, y: 510)
        c.rotate(by: degrees * .pi / 180)
        c.translateBy(x: -512, y: -510)
    }

    // The colored sheets fan out behind the page.
    c.saveGState()
    rotate(-11)
    let peach = rounded(268, 282, 399, 491, 46)
    shadow(peach, color: color(0x511305, 0.40), down: 17, blur: 25)
    shade(peach, [color(0xFFE8C5), color(0xF5B488), color(0xDC8257)], from: 287, 265, to: 395, 811)
    c.restoreGState()

    c.saveGState()
    rotate(11)
    let cream = rounded(322, 282, 434, 491, 46)
    shadow(cream, color: color(0x611504, 0.35), down: 15, blur: 26)
    shade(cream, [color(0xFFF2D2), color(0xFED5A0), color(0xF8AA6F)], from: 695, 254, to: 673, 773)
    c.restoreGState()

    let page = CGMutablePath()
    page.move(to: CGPoint(x: 331, y: 234))
    page.addLine(to: CGPoint(x: 590, y: 234))
    page.addQuadCurve(to: CGPoint(x: 621, y: 247), control: CGPoint(x: 608, y: 234))
    page.addLine(to: CGPoint(x: 734, y: 360))
    page.addQuadCurve(to: CGPoint(x: 747, y: 391), control: CGPoint(x: 747, y: 373))
    page.addLine(to: CGPoint(x: 747, y: 720))
    page.addArc(tangent1End: CGPoint(x: 747, y: 774), tangent2End: CGPoint(x: 693, y: 774), radius: 54)
    page.addLine(to: CGPoint(x: 331, y: 774))
    page.addArc(tangent1End: CGPoint(x: 277, y: 774), tangent2End: CGPoint(x: 277, y: 720), radius: 54)
    page.addLine(to: CGPoint(x: 277, y: 288))
    page.addArc(tangent1End: CGPoint(x: 277, y: 234), tangent2End: CGPoint(x: 331, y: 234), radius: 54)
    page.closeSubpath()

    shadow(page, color: color(0x5B1901, 0.46), down: 20, blur: 34)
    c.saveGState()
    c.translateBy(x: 0, y: 7)
    fill(page, color(0xD69D68))
    c.restoreGState()
    shade(page, [color(0xFFFFFF), color(0xFFFAEF), color(0xFFE9CF)], from: 455, 316, to: 602, 855)

    c.saveGState()
    c.addPath(page)
    c.clip()
    let fold = CGMutablePath()
    fold.move(to: CGPoint(x: 598, y: 225))
    fold.addLine(to: CGPoint(x: 598, y: 333))
    fold.addArc(tangent1End: CGPoint(x: 598, y: 383), tangent2End: CGPoint(x: 648, y: 383), radius: 50)
    fold.addLine(to: CGPoint(x: 757, y: 383))
    fold.addLine(to: CGPoint(x: 757, y: 225))
    fold.closeSubpath()
    shadow(fold, color: color(0x7B410D, 0.24), down: 11, blur: 20)
    shade(fold, [color(0xFFFEF8), color(0xFFE7CB), color(0xF3BF8F)], from: 602, 377, to: 682, 297)
    c.restoreGState()

    let title = rounded(356, 356, 173, 47, 23.5)
    shade(title, [color(0xED7342), color(0xCB492D)], from: 370, 360, to: 464, 405)
    for (n, width) in [312, 312, 209].enumerated() {
        let line = rounded(356, 467 + CGFloat(n) * 83, CGFloat(width), size < 64 ? 40 : 33, 17)
        fill(line, color(0x62433B))
    }
    return c.makeImage()!
}

func png(_ size: Int) throws -> Data {
    let data = NSMutableData()
    let dest = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, draw(size: size), nil)
    guard CGImageDestinationFinalize(dest) else { throw CocoaError(.fileWriteUnknown) }
    return data as Data
}

// The ICNS container consists of typed, length-prefixed PNG representations.
func chunk(_ type: String, _ content: Data) -> Data {
    var length = UInt32(content.count + 8).bigEndian
    return Data(type.utf8) + withUnsafeBytes(of: &length) { Data($0) } + content
}

let files = FileManager.default
let resources = URL(fileURLWithPath: files.currentDirectoryPath).appendingPathComponent("Resources")
try files.createDirectory(at: resources, withIntermediateDirectories: true)
let sizes = [("icp4", 16), ("icp5", 32), ("ic07", 128), ("ic08", 256), ("ic09", 512),
             ("ic11", 32), ("ic12", 64), ("ic13", 256), ("ic14", 512), ("ic10", 1024)]
var payload = Data()
for (type, size) in sizes {
    let image = try png(size)
    payload.append(chunk(type, image))
    if size == 1024 {
        try image.write(to: resources.appendingPathComponent("Folio.png"), options: .atomic)
    }
}
try chunk("icns", payload).write(to: resources.appendingPathComponent("Folio.icns"), options: .atomic)
