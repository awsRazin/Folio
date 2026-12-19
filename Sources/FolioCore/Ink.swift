import Foundation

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

    public init(paper: Paper = .lined, strokes: [InkStroke] = [], objects: [PageObject] = []) {
        id = UUID()
        self.paper = paper
        self.strokes = strokes
        self.objects = objects
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        paper = try container.decode(Paper.self, forKey: .paper)
        strokes = try container.decode([InkStroke].self, forKey: .strokes)
        // Older notebooks only have strokes.
        objects = try container.decodeIfPresent([PageObject].self, forKey: .objects) ?? []
    }
}

public struct InkStroke: Equatable, Codable, Sendable {
    public enum Tool: String, Codable, Sendable { case pen, highlighter, eraser }
    public let tool: Tool
    public let color: Int
    public let width: CGFloat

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
}
