import CoreGraphics
import Foundation

/// An immutable page from one local PDF copy shared by all its pages and notes.
/// The file is stored separately so drawing edits never re-encode a lecture deck.
public struct PDFPageReference: Equatable, Codable, Sendable {
    public let documentID: UUID
    public let fileName: String
    public let pageNumber: Int
    public let size: CGSize

    public init(documentID: UUID, fileName: String, pageNumber: Int, size: CGSize) {
        self.documentID = documentID
        self.fileName = fileName
        self.pageNumber = pageNumber
        self.size = size
    }

    /// Preserve the cropped page's aspect ratio and keep coordinates in the
    /// range supported by packed ink, regardless of the PDF's physical size.
    public var canvasSize: CGSize {
        guard size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0 else { return InkPage.size }
        let width = size.width > size.height ? InkPage.size.height : InkPage.size.width
        let scale = min(width / size.width, 1536 / size.height)
        return CGSize(width: size.width * scale, height: size.height * scale)
    }
}

/// The paper uses fixed coordinates, independent of window size, zoom and display scale.
public struct InkPage: Identifiable, Equatable, Codable, Sendable {
    public static let size = CGSize(width: 864, height: 1120)
    public enum Paper: String, Codable, CaseIterable, Sendable {
        case blank = "Blank", lined = "Lined", dots = "Dotted", grid = "Grid"
    }
    public let id: UUID
    public var paper: Paper
    public var strokes: [InkStroke]
    public var objects: [PageObject]
    public let pdf: PDFPageReference?
    public var canvasSize: CGSize { pdf?.canvasSize ?? Self.size }

    public init(paper: Paper = .lined, strokes: [InkStroke] = [], objects: [PageObject] = [],
                pdf: PDFPageReference? = nil) {
        id = UUID()
        self.paper = paper
        self.strokes = strokes
        self.objects = objects
        self.pdf = pdf
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        paper = try container.decode(Paper.self, forKey: .paper)
        strokes = try container.decode([InkStroke].self, forKey: .strokes)
        pdf = try container.decodeIfPresent(PDFPageReference.self, forKey: .pdf)
        // Older notebooks only have strokes.
        objects = try container.decodeIfPresent([PageObject].self, forKey: .objects) ?? []
    }
}

public struct InkStroke: Equatable, Codable, Sendable {
    public enum Tool: String, Codable, Sendable { case pen, highlighter, eraser }
    public let tool: Tool
    public let color: Int
    public let width: CGFloat

    /// Cuts that travel with this stroke. Older pages only have page-wide
    /// erasers in their drawing order, so this field is absent until needed.
    public private(set) var eraserMasks: [InkStroke]?

    // Five bytes per sample keep handwriting small and quick to autosave. Coordinates
    // are signed sixteenths of a point so that strokes can cross the page boundary.
    private var samples = Data()
    public var count: Int { samples.count / 5 }

    public init(tool: Tool, color: Int, width: CGFloat) {
        self.tool = tool
        self.color = color
        self.width = width
    }

    public mutating func append(_ point: CGPoint, pressure: CGFloat? = nil) {
        for value in [point.x, point.y] {
            let quantized = Int16((min(2047, max(-2047, value)) * 16).rounded())
            samples.append(UInt8(truncatingIfNeeded: quantized))
            samples.append(UInt8(truncatingIfNeeded: quantized >> 8))
        }
        samples.append(UInt8((min(1, max(0, pressure ?? 1)) * 255).rounded()))
    }

    public subscript(index: Int) -> (location: CGPoint, width: CGFloat) {
        let i = index * 5
        func coordinate(_ offset: Int) -> CGFloat {
            CGFloat(Int16(samples[offset]) | (Int16(samples[offset + 1]) << 8)) / 16
        }
        let point = CGPoint(x: coordinate(i), y: coordinate(i + 2))
        let pressure = CGFloat(samples[i + 4]) / 255
        return (point, tool == .pen ? width * (0.24 + 0.76 * pressure) : width)
    }

    /// Translate the packed samples without converting pressure to width and back.
    func translated(by offset: CGPoint, masks: [InkStroke] = []) -> InkStroke {
        var copy = self
        let dx = Int((offset.x * 16).rounded()), dy = Int((offset.y * 16).rounded())
        copy.samples.withUnsafeMutableBytes { (bytes: UnsafeMutableRawBufferPointer) in
            for i in stride(from: 0, to: count * 5, by: 5) {
                for j in [i, i + 2] {
                    let value = Int16(bytes[j]) | Int16(bytes[j + 1]) << 8
                    let moved = Int16(clamping: Int(value) + (j == i ? dx : dy))
                    bytes[j] = UInt8(truncatingIfNeeded: moved)
                    bytes[j + 1] = UInt8(truncatingIfNeeded: moved >> 8)
                }
            }
        }
        if eraserMasks != nil || !masks.isEmpty {
            copy.eraserMasks = ((eraserMasks ?? []) + masks).map { $0.translated(by: offset) }
        }
        return copy
    }

    /// The canvas, PDF and selection tests use the same rounded curves, grouped
    /// into runs of similar pressure. Single-sample dots are drawn separately.
    public var runs: [(path: CGPath, width: CGFloat)] {
        guard count > 1 else { return [] }
        var previous = self[0]
        var cursor = previous.location
        var path = CGMutablePath()
        path.move(to: cursor)
        var result: [(path: CGPath, width: CGFloat)] = [(path, previous.width)]
        for i in 1..<count {
            let current = self[i]
            let midpoint = CGPoint(x: (previous.location.x + current.location.x) / 2,
                                   y: (previous.location.y + current.location.y) / 2)
            if let last = result.last, abs(previous.width - last.width) > 0.15 {
                path = CGMutablePath()
                path.move(to: cursor)
                result.append((path, previous.width))
            }
            path.addQuadCurve(to: midpoint, control: previous.location)
            previous = current
            cursor = midpoint
        }
        path.addLine(to: previous.location)
        return result
    }
}
