// From the project root: swift Artwork/DrawLandscape.swift
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

typealias Point = CGPoint
typealias Path = [Point]

let scale = 3
let width = 216, height = 156
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let context = CGContext(data: nil, width: width * scale, height: height * scale,
                        bitsPerComponent: 8, bytesPerRow: 0, space: space,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
context.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
context.translateBy(x: 0, y: CGFloat(height))
context.scaleBy(x: 1, y: -1)
context.setLineCap(.round)
context.setLineJoin(.round)

func pigment(_ rgb: Int, _ alpha: CGFloat) -> CGColor {
    CGColor(colorSpace: space, components: [
        CGFloat((rgb >> 16) & 255) / 255, CGFloat((rgb >> 8) & 255) / 255, CGFloat(rgb & 255) / 255, alpha
    ])!
}
func ink(_ opacity: CGFloat) -> CGColor { pigment(0x69574A, opacity) }
func p(_ x: CGFloat, _ y: CGFloat) -> Point { Point(x: x, y: y) }
func path(_ coords: [CGFloat]) -> Path {
    stride(from: 0, to: coords.count, by: 2).map { p(coords[$0], coords[$0 + 1]) }
}

// Stable seeds allow the linework to be regenerated exactly.
var seed: UInt64 = 739497013
func rnd(_ min: CGFloat = 0, _ max: CGFloat = 1) -> CGFloat {
    seed = seed &* 6364136223846793005 &+ 1442695040888963407
    return min + (max - min) * (CGFloat(seed >> 32) / CGFloat(UInt32.max))
}

func ragged(_ points: Path, roughness: CGFloat, step: CGFloat = 0.55) -> Path {
    var result: Path = []
    func divide(_ a: Point, _ b: Point) {
        let dx = b.x - a.x, dy = b.y - a.y
        let length = hypot(dx, dy)
        if length < step {
            result.append(a)
            return
        }
        let displace = min(pow(length, 0.72), 6.5) * roughness
        let t = rnd(0.37, 0.63)
        let k = rnd(-displace, displace) / length
        let mid = p(a.x + t * dx - k * dy, a.y + t * dy + k * dx)
        divide(a, mid)
        divide(mid, b)
    }
    for (a, b) in zip(points, points.dropFirst()) { divide(a, b) }
    result.append(points.last!)
    return result
}

func fill(_ points: Path, _ color: CGColor) {
    context.addLines(between: points)
    context.closePath()
    context.setFillColor(color)
    context.fillPath()
}
func stroke(_ points: Path, _ thickness: CGFloat, _ opacity: CGFloat) {
    context.addLines(between: points)
    context.setStrokeColor(ink(opacity))
    context.setLineWidth(thickness)
    context.strokePath()
}
func clip(_ points: Path) {
    context.addLines(between: points)
    context.closePath()
    context.clip()
}
func cut(_ points: Path) {
    context.setBlendMode(.clear)
    fill(points, ink(1))
    context.setBlendMode(.normal)
}
func flick(_ points: Path, _ thickness: CGFloat, _ opacity: CGFloat) {
    var left: Path = [], right: Path = []
    for (i, pt) in points.enumerated() {
        let t = CGFloat(i) / CGFloat(points.count - 1)
        let prev = points[max(i - 1, 0)], next = points[min(i + 1, points.count - 1)]
        let dx = next.x - prev.x, dy = next.y - prev.y
        let half = thickness * (0.06 + 0.45 * pow(sin(.pi * t), 0.6)) / max(0.01, hypot(dx, dy))
        left.append(p(pt.x + dy * half, pt.y - dx * half))
        right.append(p(pt.x - dy * half, pt.y + dx * half))
    }
    fill(left + right.reversed(), ink(opacity))
}

func horizon(_ edge: Path) -> Path { edge + [p(edge.last!.x, 170), p(edge.first!.x, 170)] }

// Broken, individually tapered lines follow the fall of the mountainsides.
func hatch(_ area: Path, slope: CGFloat, spacing: CGFloat, strength: CGFloat) {
    let xs = area.map(\.x), ys = area.map(\.y)
    let top = ys.min()!, bottom = ys.max()!, distance = bottom - top
    context.saveGState()
    clip(area)
    var start = xs.min()! - max(0, distance * slope)
    let end = xs.max()! - min(0, distance * slope)
    while start < end {
        var y = top - rnd(0, 18)
        let tilt = slope + rnd(-0.047, 0.047)
        while y < bottom {
            let length = rnd(2, 21)
            let a = p(start + (y - top) * tilt, y)
            let b = p(a.x + length * tilt, y + length)
            let mark = ragged([a, b], roughness: 0.06, step: 0.8)
            flick(mark, rnd(0.24, 0.67), strength * rnd(0.42, 1))
            y += length + rnd(-0.6, 3)
        }
        start += rnd(spacing * 0.68, spacing * 1.22)
    }
    context.restoreGState()
}

func mountain(_ coordinates: [CGFloat], strength: CGFloat, shadows: [[CGFloat]], grooves: [[CGFloat]]) {
    let ridge = ragged(path(coordinates), roughness: 0.245)
    let face = horizon(ridge)
    cut(face)
    context.saveGState()
    clip(face)
    fill(face, ink(strength * 0.036))
    hatch(face, slope: -0.92, spacing: 2.45, strength: strength * 0.23)
    for piece in shadows {
        let rocks = ragged(path(piece), roughness: 0.32)
        fill(rocks, ink(strength * 0.14))
        hatch(rocks, slope: 0.67, spacing: 1.07, strength: strength * 0.72)
        stroke(rocks, 0.28, strength * 0.35)
    }
    for groove in grooves {
        let crag = ragged(path(groove), roughness: 0.29)
        flick(crag, rnd(0.51, 1.03), strength * 0.75)
        for i in stride(from: 0, to: crag.count, by: 4) {
            let pt = crag[i], length = rnd(2, 12)
            let tip = p(pt.x - 0.85 * length, pt.y + length * rnd(0.65, 1.2))
            flick(ragged([pt, tip], roughness: 0.2), rnd(0.27, 0.69), strength * rnd(0.3, 0.8))
        }
    }
    context.restoreGState()
    stroke(ridge, 0.62, strength * 0.9)
}

// An uneven sun and high, wispy clouds.
let disc = (0...130).map { i -> Point in
    let theta = CGFloat(i) * .pi / 65
    let radius = rnd(18.52, 18.80)
    return p(147 + radius * cos(theta), 41 + radius * sin(theta))
}
fill(disc, pigment(0xCF6B43, 0.74))
context.saveGState()
clip(disc)
context.setBlendMode(.destinationOut)
for _ in 0..<3100 {
    let size = rnd(0.10, 0.63)
    context.setFillColor(ink(rnd(0.04, 0.34)))
    context.fillEllipse(in: CGRect(x: rnd(128, 166), y: rnd(22, 60), width: size, height: size))
}
context.restoreGState()

for (x, y, length) in [(112.0,45.4,29.0),(122,46.6,22),(154,36.6,25),(151,37.6,20),(161,38.5,25),
                        (23,41,16),(27,42.2,23),(178,42.6,17),(116,49.1,14)] {
    let mark = ragged([p(x, y),p(x + length, y)], roughness: 0.04)
    context.setBlendMode(.destinationOut)
    flick(mark, 1.0, 0.95)
    context.setBlendMode(.normal)
    flick(mark, 0.37, 0.36)
}

func bird(_ x: CGFloat, _ y: CGFloat, _ size: CGFloat, _ angle: CGFloat) {
    context.saveGState()
    context.translateBy(x: x, y: y)
    context.rotate(by: angle)
    context.scaleBy(x: size, y: size)
    let b = CGMutablePath()
    b.move(to: p(-5, -1.15))
    b.addCurve(to: p(0, 0), control1: p(-2.7,-1.8), control2: p(-1.4,-1.4))
    b.addCurve(to: p(4.7, -2.3), control1: p(0.8,-2.0), control2: p(2.5,-2.5))
    b.addQuadCurve(to: p(0.15, 1.4), control: p(1.6, -1.4))
    b.addQuadCurve(to: p(-5, -1.15), control: p(-1.6, -0.9))
    context.addPath(b)
    context.setFillColor(ink(0.92))
    context.fillPath()
    context.restoreGState()
}
bird(89, 22, 0.91, 0.08)
bird(101.5, 30, 0.73, -0.13)
bird(108, 18, 0.57, 0.24)

mountain([-4,70, 8,66, 20,60, 33,69, 59,50, 76,65, 96,57, 112,65, 123,54, 127,56,
          137,49, 145,58, 149,57, 158,62, 170,58, 184,48, 197,55, 205,49, 222,56],
         strength: 0.42,
         shadows: [[136,47, 140,61, 154,78, 165,62, 151,52, 137,47],
                   [184,45, 188,58, 185,57, 196,73, 206,55, 184,45],
                   [123,53, 124,62, 130,68, 129,57, 123,53]],
         grooves: [[135,53, 126,64, 111,72], [182,50, 180,56, 175,58, 168,66], [159,62, 148,73]])

mountain([-5,61, 6,54, 13,57, 23,50, 31,55, 38,53, 48,43, 52,45, 57,43, 64,35, 69,39,
          76,48, 84,51, 87,55, 91,54, 100,64, 105,63, 112,69, 123,72, 140,93, 158,100, 223,105],
         strength: 0.86,
         shadows: [[62,33, 66,43, 65,47, 73,59, 72,53, 78,58, 84,69, 91,74, 88,69, 106,87,
                    139,97, 105,53, 62,33],
                   [48,41, 47,51, 43,54, 47,58, 46,55, 52,59, 49,51, 54,45, 48,41],
                   [22,48, 26,59, 35,70, 31,61, 37,65, 39,59, 22,48],
                   [62,47, 59,59, 64,56, 69,65, 66,55, 62,47],
                   [59,63, 50,74, 61,69, 66,75, 74,76, 67,68, 62,67, 59,63],
                   [77,69, 85,89, 92,91, 89,86, 107,95, 77,69]],
         grooves: [[63,36, 60,45, 54,49, 48,62, 41,66], [63,39, 62,48, 57,54, 54,61, 44,71],
                   [47,45, 42,57, 40,55, 33,62], [72,58, 69,60, 73,66, 72,70],
                   [23,51, 19,59, 14,62, 10,69], [85,55, 95,70, 116,83],
                   [63,60, 59,63, 52,70, 42,73], [66,71, 58,79, 43,84], [78,73, 71,79, 60,90]])

mountain([74,101, 108,84, 121,81, 135,70, 141,70, 146,65, 151,67, 157,59, 164,60,
          168,56, 173,61, 181,63, 184,67, 196,59, 203,63, 209,59, 222,64],
         strength: 0.70,
         shadows: [[168,54, 169,63, 173,73, 173,67, 184,80, 193,81, 187,70, 197,78, 193,69, 168,54],
                   [157,57, 158,65, 154,70, 166,77, 161,69, 166,58, 157,57],
                   [146,63, 144,72, 150,79, 148,72, 151,66, 146,63],
                   [196,57, 197,66, 207,76, 203,62, 196,57]],
         grooves: [[167,59, 158,73, 150,75, 143,84], [157,61, 151,69, 142,79],
                   [133,74, 124,84, 118,85, 108,93], [178,67, 172,76, 161,81, 148,94],
                   [165,77, 154,84, 128,99], [196,60, 190,71, 185,74]])

func pine(_ base: Point, _ height: CGFloat, _ alpha: CGFloat) {
    context.saveGState()
    context.translateBy(x: base.x, y: base.y)
    context.rotate(by: rnd(-0.055, 0.055))
    let breadth = rnd(0.17, 0.26) * height
    let trunk = max(0.16, height * 0.014)
    fill([p(-trunk, 0), p(0, -height * 1.025), p(trunk, 0)], ink(alpha))
    let count = max(7, Int(height * 0.92))
    for side: CGFloat in [-1, 1] {
        for n in 1...count {
            let t = (CGFloat(n) + rnd(-0.65, 0.65)) / CGFloat(count)
            let y = height * (0.90 * t - 1)
            let span = side * breadth * pow(t, 0.74) * rnd(0.54, 1.1)
            let drop = abs(span) * rnd(0.26, 0.77)
            let start = p(0, y), end = p(span, y + drop)
            let middle = p(span * 0.55, y + drop * 0.79)
            flick([start, middle, end], max(0.40, height * 0.024), alpha)
            if height > 8 {
                let twigs = max(2, Int(abs(span) * 1.7))
                for i in 0..<twigs {
                    let k = CGFloat(i) / CGFloat(twigs)
                    let x1 = k * span
                    let y1 = y + drop * (1.8 * k - 0.8 * k * k)
                    let len = rnd(0.023, 0.082) * height * (1 - 0.62 * k)
                    let x2 = x1 + len * side * rnd(0.27, 0.83)
                    let y2 = y1 + len * rnd(-0.63, 1.12)
                    fill([p(x1, y1 - trunk * 0.31), p(x2, y2), p(x1, y1 + trunk * 0.8)], ink(alpha))
                }
            }
        }
    }
    context.restoreGState()
}

func hill(_ coords: [CGFloat], _ tone: CGFloat, _ treeHeight: CGFloat) {
    let ridge = ragged(path(coords), roughness: 0.12, step: 0.57)
    let area = horizon(ridge)
    cut(area)
    fill(area, ink(tone * 0.44))
    hatch(area, slope: rnd(-0.65,-0.35), spacing: 1.12, strength: tone * 0.45)
    var last: CGFloat = -20
    for pt in ridge where pt.x > last {
        let size = treeHeight * rnd(0.31, 1.19) * (0.83 + 0.17 * sin(pt.x * 0.26))
        pine(p(pt.x, pt.y + size * 0.22), size, tone * rnd(0.70, 1.25))
        last = pt.x + size * rnd(0.054, 0.21)
    }
}
hill([-3,76, 16,73, 33,77, 47,85, 69,88, 92,97, 109,100, 131,110, 222,96], 0.32, 4.1)
hill([-3,112, 61,115, 91,109, 110,100, 130,97, 151,89, 171,87, 203,74, 222,76], 0.45, 5.8)
hill([-3,88, 8,90, 35,94, 47,99, 61,101, 83,110, 98,113, 121,122, 151,126, 222,147], 0.55, 8.4)
hill([-3,155, 44,141, 82,129, 117,123, 141,115, 164,105, 178,104, 199,95, 222,89], 0.68, 10)
hill([-3,105, 33,114, 60,122, 82,132, 111,139, 142,143, 180,154, 222,165], 0.72, 13)
hill([-3,174, 61,158, 103,152, 143,140, 176,125, 204,123, 222,115], 0.75, 15)

for x in stride(from: -3.0, through: 221.0, by: 2) {
    let d = abs(x - 106) / 110
    let bottom = 159.0 - 23 * pow(d, 1.4)
    pine(p(x, bottom), rnd(8,18) + d * 13, rnd(0.55, 0.85))
}
for (x, y, h) in [(0.0,166.0,68.0), (11,160,55), (20,163,81), (34,165,54), (47,161,65),
                  (58,159,39), (70,164,47), (83,164,33), (97,166,36), (113,162,26), (132,166,41),
                  (142,163,37), (158,162,59), (172,163,51), (183,165,75), (196,165,61), (210,161,83)] {
    pine(p(x,y), h, rnd(0.79, 1))
}

let destination = URL(fileURLWithPath: "Resources/Landscape.png")
let output = CGImageDestinationCreateWithURL(destination as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(output, context.makeImage()!, nil)
guard CGImageDestinationFinalize(output) else { throw CocoaError(.fileWriteUnknown) }
