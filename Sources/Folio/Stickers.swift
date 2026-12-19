import SwiftUI

enum FolioSticker: String, CaseIterable, Identifiable {
    case sun, flower, heart, shootingStar
    case coffee, sprout, peach, rainbow
    case moon, lightning, smiley, checkmark
    case pencil, camera, bow, book

    var id: String { rawValue }
    var name: String {
        switch self {
        case .sun: return "Sunny day"
        case .flower: return "Daisy"
        case .heart: return "Love"
        case .shootingStar: return "Shooting star"
        case .coffee: return "Coffee break"
        case .sprout: return "New growth"
        case .peach: return "Peach"
        case .rainbow: return "Rainbow"
        case .moon: return "Sweet dreams"
        case .lightning: return "Energy"
        case .smiley: return "Wink"
        case .checkmark: return "Done"
        case .pencil: return "Pencil"
        case .camera: return "Camera"
        case .bow: return "Ribbon"
        case .book: return "Reading time"
        }
    }

    private static let art = Dictionary(uniqueKeysWithValues: allCases.map { ($0, StickerArt($0)) })

    /// Vector paths use a 100-unit, top-left-origin square in every drawing destination.
    func draw(in context: CGContext, rect: CGRect) {
        let side = min(rect.width, rect.height)
        guard side > 0, let illustration = Self.art[self] else { return }
        context.saveGState()
        defer { context.restoreGState() }
        context.translateBy(x: rect.midX, y: rect.midY)
        context.scaleBy(x: side / 100, y: side / 100)
        context.translateBy(x: -50, y: -50)
        illustration.draw(in: context)
    }
}

struct StickerPicker: View {
    let onPick: (FolioSticker) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Stickers").font(.headline).foregroundStyle(Color.ink)
                .padding(.leading, 4)
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(60), spacing: 6), count: 4), spacing: 5) {
                ForEach(FolioSticker.allCases) { sticker in
                    Button { onPick(sticker) } label: {
                        Canvas { context, size in
                            context.withCGContext { cg in
                                sticker.draw(in: cg, rect: CGRect(origin: .zero, size: size))
                            }
                        }
                        .frame(width: 54, height: 54)
                        .frame(width: 60, height: 60)
                        .modifier(HoverSurface(radius: 10))
                    }
                    .buttonStyle(.plain).help(sticker.name).accessibilityLabel(sticker.name)
                }
            }
        }
        .padding(16).frame(width: 290)
        .background(Color.column)
    }
}

private struct StickerArt {
    private struct Layer {
        let path: CGPath
        let color: CGColor
        let gradient: CGGradient?
    }
    private var layers: [Layer] = []
    private let brown = 0x593C39
    private let ivory = 0xFFF6DF
    private let white = 0xFFFFFF

    // The entire cutout casts one shadow, including small overlapping shapes.
    func draw(in c: CGContext) {
        let pixel = hypot(c.ctm.a, c.ctm.b)
        c.saveGState()
        c.setShadow(offset: CGSize(width: 0, height: -1.6 * pixel), blur: 2.8 * pixel,
                    color: CGColor(srgbRed: 0.2, green: 0.09, blue: 0.04, alpha: 0.32))
        c.beginTransparencyLayer(in: CGRect(x: -4, y: -4, width: 108, height: 108), auxiliaryInfo: nil)
        c.setLineJoin(.round)
        c.setStrokeColor(CGColor(gray: 1, alpha: 1))
        c.setFillColor(CGColor(gray: 1, alpha: 1))
        c.setLineWidth(7.5)
        for layer in layers {
            c.addPath(layer.path)
            c.drawPath(using: .fillStroke)
        }
        c.endTransparencyLayer()
        c.restoreGState()
        for layer in layers {
            c.addPath(layer.path)
            if let gradient = layer.gradient {
                let b = layer.path.boundingBoxOfPath
                c.saveGState()
                c.clip()
                c.drawLinearGradient(gradient, start: CGPoint(x: b.midX - b.width * 0.24, y: b.minY),
                                     end: CGPoint(x: b.midX + b.width * 0.24, y: b.maxY),
                                     options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
                c.restoreGState()
            } else {
                c.setFillColor(layer.color)
                c.fillPath()
            }
        }
    }

    private mutating func paint(_ shape: CGPath, _ top: Int, _ bottom: Int? = nil) {
        func color(_ hex: Int) -> CGColor {
            CGColor(srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat(hex >> 8 & 255) / 255,
                    blue: CGFloat(hex & 255) / 255, alpha: 1)
        }
        let start = color(top)
        let gradient = bottom.flatMap {
            CGGradient(colorsSpace: start.colorSpace, colors: [start, color($0)] as CFArray, locations: nil)
        }
        layers.append(Layer(path: shape, color: start, gradient: gradient))
    }

    private mutating func line(_ shape: CGPath, _ weight: CGFloat, _ color: Int, _ end: Int? = nil) {
        paint(shape.copy(strokingWithWidth: weight, lineCap: .round, lineJoin: .round, miterLimit: 2), color, end)
    }

    private func oval(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat, _ ry: CGFloat? = nil,
                      angle: CGFloat = 0) -> CGPath {
        var t = CGAffineTransform(translationX: x, y: y).rotated(by: angle)
        let v = ry ?? radius
        return CGPath(ellipseIn: CGRect(x: -radius, y: -v, width: 2*radius, height: 2*v), transform: &t)
    }

    private func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> CGPath {
        CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: r, cornerHeight: r, transform: nil)
    }

    private func polygon(_ points: CGFloat...) -> CGPath {
        let path = CGMutablePath()
        for i in stride(from: 0, to: points.count, by: 2) {
            let p = CGPoint(x: points[i], y: points[i + 1])
            if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
        }
        return path
    }

    private func curve(_ x: CGFloat, _ y: CGFloat, _ segments: CGFloat...) -> CGPath {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: x, y: y))
        for i in stride(from: 0, to: segments.count, by: 6) {
            path.addCurve(to: CGPoint(x: segments[i+4], y: segments[i+5]),
                          control1: CGPoint(x: segments[i], y: segments[i+1]),
                          control2: CGPoint(x: segments[i+2], y: segments[i+3]))
        }
        return path
    }

    private mutating func sparkle(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ color: Int) {
        paint(curve(x, y-r, x+r*0.15,y-r*0.26, x+r*0.22,y-r*0.18, x+r*0.83,y,
                    x+r*0.22,y+r*0.18, x+r*0.15,y+r*0.26, x,y+r,
                    x-r*0.15,y+r*0.26, x-r*0.22,y+r*0.18, x-r*0.83,y,
                    x-r*0.22,y-r*0.18, x-r*0.15,y-r*0.26, x,y-r), color)
    }

    private mutating func smile(_ x: CGFloat, _ y: CGFloat, _ s: CGFloat, wink: Bool = false) {
        paint(oval(x-10*s, y, 2.5*s, 4*s), brown)
        if wink {
            line(curve(x+6*s,y, x+9*s,y-4*s, x+12*s,y-3*s, x+15*s,y), 2.4*s, brown)
        } else {
            paint(oval(x+10*s, y, 2.5*s, 4*s), brown)
        }
        paint(oval(x-16*s, y+5*s, 4.3*s, 2.8*s), 0xF58A68)
        paint(oval(x+16*s, y+5*s, 4.3*s, 2.8*s), 0xF58A68)
        line(curve(x-5*s,y+6*s, x-3*s,y+11*s, x+3*s,y+11*s, x+5*s,y+6*s), 2.3*s, brown)
    }

    init(_ sticker: FolioSticker) {
        switch sticker {
        case .sun:
            for i in 0..<12 {
                let a = CGFloat(i) * .pi / 6
                let x = 50 + cos(a) * 33, y = 49 + sin(a) * 33
                paint(oval(x,y, i.isMultiple(of: 2) ? 8.5 : 6, 3.7, angle: a), 0xFFB135, 0xF47A2D)
            }
            paint(oval(50,49,28), 0xFFDF5F, 0xFFA030)
            line(curve(30,40, 32,35, 35,32, 39,30), 3, 0xFFF6AD)
            smile(50,48,1.04)
        case .flower:
            for i in 0..<8 {
                let a = CGFloat(i) * .pi / 4 + 0.2
                let x = 50 + 23*cos(a), y = 49 + 23*sin(a)
                paint(oval(x,y,17,12,angle:a), 0xFFA9AE, 0xEF5C79)
                line(polygon(x,y,50+12*cos(a),49+12*sin(a)), 2.5, 0xDA5067)
            }
            paint(oval(50,50,17), 0xF27050)
            paint(oval(50,48,17), 0xFFED8E, 0xFFBB3C)
            smile(50,47,0.68)
        case .heart:
            paint(curve(49,85, 44,80, 8,57, 12,35, 15,14, 36,12, 49,28,
                        59,8, 86,12, 88,33, 91,55, 62,79, 53,85, 52,86, 50,86, 49,85), 0xFF7680, 0xCB2559)
            line(curve(22,37, 22,31, 27,26, 32,26), 4.6, 0xFFCED0)
            line(curve(56,76, 61,73, 69,65, 73,60), 3, 0xB63255)
            sparkle(70,35,10,ivory)
        case .shootingStar:
            for i in 0...2 {
                let d = CGFloat(i) * 9
                line(curve(15+d,72+d*0.6, 22+d,50+d, 39+d,35+d, 65,35+d),
                     9.6, [0xF86879,0xFF9F51,0xA07CDE][i])
            }
            let star = polygon(64,15, 72,30, 88,33, 76,45, 78,62, 62,54, 46,61, 49,44, 38,31, 55,30, 64,15)
            line(star, 5, 0xF39B2E)
            paint(star, 0xFFF77D, 0xFFB839)
            line(polygon(57,35,63,25), 3.2, ivory)
            sparkle(26,30,7,0xF89D42)
            sparkle(61,74,7,0x9A76CE)
        case .coffee:
            line(curve(62,42, 95,30, 93,66, 68,65), 8.5, 0xDD684B, 0xB64231)
            for x: CGFloat in [32,47,62] {
                line(curve(x,26, x+7,20,x-6,18,x,11),3.1,0xB8927F)
            }
            paint(curve(14,36, 14,65, 18,82, 36,84, 57,88, 75,83, 75,36), 0xFA9372, 0xD94E37)
            paint(oval(44.5,36,30.5,7.8),ivory)
            paint(oval(44.5,37,26,4.6),0x733F2E,0xBA7153)
            line(curve(21,49,21,53,22,58,24,62),3.2,0xFFBFA2)
            paint(curve(46,72, 17,54, 41,47, 46,57, 53,47, 73,54, 46,72), ivory)
        case .sprout:
            line(curve(49,82, 45,58, 51,40, 62,31),5,0x34764C)
            paint(curve(48,49, 43,28, 59,12, 86,13, 86,39, 74,53, 48,49),0xABE275,0x439D64)
            paint(curve(48,63, 24,66, 13,54, 12,34, 28,31, 51,39, 48,63),0x83CA77,0x2D936D)
            line(curve(49,51,57,41,64,35,74,28),3,0x357858)
            line(curve(47,63,40,54,34,50,25,46),3,0x26765A)
            paint(curve(22,84,32,69,60,66,76,84,60,90,38,90,22,84),0xB67655,0x7A473A)
            paint(oval(40,79,3,1.8),0xE1AD7B)
            sparkle(31,21,8,0xEDAE3E)
        case .peach:
            paint(curve(48,32,44,18,57,9,77,12,74,29,63,35,48,32),0x98D666,0x3C9050)
            line(curve(48,34,49,26,45,19,38,16),4.4,0x7A573A)
            paint(curve(50,31,84,16,102,62,57,84,53,87,48,88,42,84,1,70,5,18,50,31),
                  0xFFD58D,0xF4755A)
            paint(curve(50,31,84,16,102,62,57,84,69,63,68,43,50,31),0xFFAF71,0xED5562)
            line(curve(25,48,27,42,30,39,34,39),4,0xFFF6BE)
            paint(oval(26,57,2),0xFFF1BD)
            line(curve(50,31,60,35,64,46,64,55),2.6,0xE7694E)
        case .rainbow:
            for i in 0...3 {
                let r = 37 - CGFloat(i) * 8.5
                line(curve(50-r,64,50-r,64-r*1.49,50+r,64-r*1.49,50+r,64),
                     9,[0xEF6465,0xFFB54E,0x64BA95,0x8C82CB][i])
            }
            for x: CGFloat in [24,76] {
                paint(curve(x-14,74,x-21,70,x-19,61,x-12,60,x-10,48,x+6,48,x+9,60,
                            x+20,58,x+20,74,x+10,75,x+6,76,x-11,75,x-14,74),0xF7FDFF,0xACDAEF)
                smile(x,64,0.49)
            }
        case .moon:
            paint(curve(53,12,27,39,57,73,86,54,80,91,34,99,17,66,4,42,20,15,53,12),0xAFACFF,0x6351AB)
            line(curve(23,40,25,34,29,30,33,28),3.8,0xDCDCFF)
            line(curve(30,54,32,59,38,59,41,54),2.8,0x413568)
            paint(oval(28,62,4,2.6),0xF4A0B1)
            sparkle(67,28,16,0xFFBE36)
            sparkle(54,43,6,0xFB9456)
            sparkle(84,41,5,0xFCA955)
        case .lightning:
            let bolt = polygon(53,12,76,12,56,42,76,40,33,86,43,55,22,57,53,12)
            line(bolt,5,0xE88724)
            paint(bolt,0xFFEC64,0xFEB32F)
            line(polygon(54,21,38,44),3,0xFFF9B8)
            sparkle(25,26,9,0xFF8E44)
            sparkle(73,66,9,0xFEAB32)
        case .smiley:
            paint(oval(50,51,38),0xE29C2F)
            paint(oval(50,48,38),0xFFF591,0xFFBC31)
            line(curve(23,35,25,30,31,24,38,22),4,0xFFF9CE)
            smile(50,46,1.55,wink:true)
            sparkle(80,23,9,0xFD8A50)
        case .checkmark:
            paint(box(14,16,71,71,21),0x238467)
            paint(box(14,12,71,71,21),0x86D998,0x28AC85)
            line(curve(22,32,22,25,28,20,35,20),3,0xC5F0AF)
            line(polygon(31,51,45,65,69,36),11,0x238467)
            line(polygon(31,47,45,61,69,32),11,white)
        case .pencil:
            line(polygon(39,85,83,85),3,0x756064)
            paint(polygon(13,84,21,56,41,76,13,84),0xFFE0AD,0xE9AC75)
            paint(polygon(13,84,16,72,25,81,13,84),0x4D4156)
            paint(polygon(21,56,60,17,80,37,41,76,21,56),0xFFDA4E,0xF8982C)
            paint(polygon(35,70,74,31,80,37,41,76,35,70),0xDB6F32)
            line(polygon(31,53,55,29),3,ivory)
            paint(curve(59,18,71,5,71,5,83,16,92,25,85,31,79,38),0xFFA7AB,0xE96175)
            paint(polygon(53,24,61,16,81,36,73,44,53,24),0xBDDAD7,0x5F9D9E)
            line(polygon(60,22,65,27),2,white)
        case .camera:
            paint(box(21,20,14,13,4),0x5D5064)
            paint(box(40,15,26,17,6),0x554A5F)
            paint(box(10,25,80,56,12),0x615568,0x392F47)
            paint(box(10,25,80,23,10),0x94DAD9,0x56ACB3)
            paint(box(10,37,80,8,0),0x70BCC4)
            paint(oval(51,53,24),0xFFF3CA,0xECB675)
            paint(oval(51,53,19),0x7566A6,0x241E3B)
            paint(oval(51,53,12),0x352945,0x705B98)
            paint(oval(45,47,5),white)
            paint(oval(56,59,3),0xCEB8F0)
            paint(oval(21,36,4),0xF45759)
            sparkle(80,23,11,0xFFBD44)
        case .bow:
            paint(curve(48,51,43,68,36,77,22,82,23,78,23,74,24,71,
                        20,70,15,70,12,68,28,64,32,58,38,48),0xD55573,0xFF929E)
            paint(curve(51,51,57,68,66,77,78,83,76,78,76,74,76,71,
                        80,70,85,71,89,68,72,63,68,58,61,48),0xCC4267,0xFF8494)
            paint(curve(50,41,24,10,10,13,11,37,10,59,15,66,50,50,
                        85,66,92,59,89,34,88,13,77,9,50,41),0xFFA4AE,0xE75173)
            line(curve(28,36,33,37,40,41,44,45),3,0xCA4564)
            line(curve(57,45,64,39,69,37,73,36),3,0xCA4564)
            paint(box(40,34,20,23,8),0xFFACAE,0xE64F6E)
            line(curve(18,34,18,28,20,25,24,26),3,0xFFDBD3)
        case .book:
            paint(box(10,24,80,56,6),0x247D83)
            paint(oval(50,78,9,5),0x247D83)
            paint(curve(14,19,25,15,40,16,50,23,60,16,75,15,86,19,
                        86,36,86,53,86,73,72,69,60,70,50,77,40,70,28,69,14,73),0xFFF9DB,0xEAC995)
            paint(curve(14,19,25,15,40,16,50,23,50,40,50,60,50,77,40,70,28,69,14,73),0xFFF5CF,0xF7DEAE)
            line(polygon(50,25,50,75),2.4,0xCC9F76)
            for y: CGFloat in [32,41,50,59] {
                line(curve(21,y,27,y-2,36,y-2,43,y+2),2.7,0xA77D60)
                line(curve(57,y+2,64,y-2,71,y-2,79,y),2.7,0xA77D60)
            }
            paint(polygon(65,17,76,16,76,46,70.5,41,65,46,65,17),0xF57967,0xC93B4F)
        }
    }
}
