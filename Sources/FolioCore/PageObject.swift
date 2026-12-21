import CoreGraphics
import Foundation

public enum PageShape: String, Codable, CaseIterable, Sendable {
    case circle, ellipse, square, rectangle, triangle, diamond, line, arrow, star, sine

    public var isLine: Bool { self == .line || self == .arrow }
    public var canFill: Bool { !isLine && self != .sine }
    public var displayName: String { self == .sine ? "Sine wave" : rawValue.capitalized }
    public var isRegular: Bool { self == .square || self == .circle }
}

/// All coordinates are in the page's fixed paper space. Image data is embedded
/// so pages remain portable when the imported file moves or goes offline.
public struct PageObject: Identifiable, Codable, Equatable, Sendable {
    public enum Content: Codable, Equatable, Sendable {
        case image(Data)
        case sticker(String)
        case shape(PageShape)
        case text(String)
    }
    public var id: UUID
    public var content: Content
    public var frame: CGRect
    public var color: Int
    public var width: CGFloat
    public var filled: Bool
    public var flipX: Bool
    public var flipY: Bool

    /// Optional style and local coordinates keep earlier page layouts readable.
    public var vertices: [CGPoint]?
    public var waveCycles: Double?
    public var wavePhase: Double?
    public var fontSize: CGFloat?
    public var bold: Bool?

    public init(_ content: Content, frame: CGRect, color: Int = 0x24282E,
                width: CGFloat = 3.5, filled: Bool = false,
                flipX: Bool = false, flipY: Bool = false) {
        id = UUID()
        self.content = content
        self.frame = frame
        self.color = color
        self.width = width
        self.filled = filled
        self.flipX = flipX
        self.flipY = flipY
    }

    public var shape: PageShape? {
        if case let .shape(value) = content { return value }
        return nil
    }

    public var text: String? {
        if case .text(let value) = content { return value }
        return nil
    }

    public var locksAspect: Bool { text == nil && (shape?.isRegular ?? true) }

    public mutating func move(to origin: CGPoint, pageSize: CGSize = InkPage.size) {
        // A slide or a narrow PDF can be shorter than an inserted image.
        if frame.width > pageSize.width || frame.height > pageSize.height {
            let factor = min(pageSize.width / frame.width, pageSize.height / frame.height)
            frame.size = CGSize(width: frame.width * factor, height: frame.height * factor)
        }
        frame.origin = CGPoint(x: max(0, min(origin.x, pageSize.width - frame.width)),
                               y: max(0, min(origin.y, pageSize.height - frame.height)))
    }

    /// Resize from a fixed opposite corner, keeping the object on its paper.
    public mutating func resize(from anchor: CGPoint, to point: CGPoint, proportional: Bool = false,
                                pageSize: CGSize = InkPage.size) {
        let xSign: CGFloat = anchor.x == frame.minX ? 1 : -1
        let ySign: CGFloat = anchor.y == frame.minY ? 1 : -1
        let limitX = xSign > 0 ? pageSize.width - anchor.x : anchor.x
        let limitY = ySign > 0 ? pageSize.height - anchor.y : anchor.y
        let minimum: CGFloat = shape?.isLine == true ? 0 : 16
        var w = min(limitX, max(minimum, (point.x - anchor.x) * xSign))
        var h = min(limitY, max(minimum, (point.y - anchor.y) * ySign))
        if (locksAspect || proportional) && frame.width > 0 && frame.height > 0 {
            let factor = min(max(w / frame.width, h / frame.height),
                             limitX / frame.width, limitY / frame.height)
            w = frame.width * factor
            h = frame.height * factor
        }
        frame = CGRect(x: anchor.x, y: anchor.y, width: w * xSign, height: h * ySign).standardized
    }

    public static func drawn(_ shape: PageShape, from start: CGPoint, to end: CGPoint,
                             color: Int, width: CGFloat, filled: Bool, pageSize: CGSize = InkPage.size) -> PageObject {
        let dx = end.x - start.x
        let dy = end.y - start.y
        let side = min(max(abs(dx), abs(dy)),
                       dx < 0 ? start.x : pageSize.width - start.x,
                       dy < 0 ? start.y : pageSize.height - start.y)
        let w = shape.isRegular ? (dx < 0 ? -side : side) : dx
        let h = shape.isRegular ? (dy < 0 ? -side : side) : dy
        let box = CGRect(x: start.x, y: start.y, width: w, height: h).standardized
        return PageObject(.shape(shape), frame: box, color: color, width: width, filled: filled,
                          flipX: shape.isLine && dx < 0, flipY: shape.isLine && dy < 0)
    }
}
