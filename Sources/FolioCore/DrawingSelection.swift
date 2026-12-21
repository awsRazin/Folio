import CoreGraphics
import Foundation

/// A selection is local to one page revision. Object IDs are stable and ink
/// indices follow the page's paint order. Erasers are never selected directly.
public struct DrawingSelection: Equatable, Sendable {
    public var objectIDs: Set<UUID>
    public var strokes: Set<Int>

    public init(objectIDs: Set<UUID> = [], strokes: Set<Int> = []) {
        self.objectIDs = objectIDs
        self.strokes = strokes
    }

    public var isEmpty: Bool { objectIDs.isEmpty && strokes.isEmpty }
    public var count: Int { objectIDs.count + strokes.count }

    public mutating func toggle(_ other: DrawingSelection) {
        objectIDs.formSymmetricDifference(other.objectIDs)
        strokes.formSymmetricDifference(other.strokes)
    }

    public static func marquee(_ rect: CGRect, in page: InkPage) -> DrawingSelection {
        let box = rect.standardized
        var selection = DrawingSelection()
        for item in page.objects where box.contains(item.frame) {
            selection.objectIDs.insert(item.id)
        }
        let ink = InkIndex(page)
        let paper = CGRect(origin: .zero, size: page.canvasSize)
        for i in page.strokes.indices where page.strokes[i].tool != .eraser {
            // At an edge the pen's round cap can extend beyond the paper.
            let visible = ink.visibleBounds(i).intersection(paper)
            if !visible.isNull && box.contains(visible) { selection.strokes.insert(i) }
        }
        return selection
    }

    /// Hit-test the topmost visible stroke before testing objects under the ink.
    public static func stroke(at point: CGPoint, tolerance: CGFloat, in page: InkPage) -> Int? {
        let slop = max(0, tolerance)
        let ink = InkIndex(page)
        for i in page.strokes.indices.reversed() {
            let stroke = page.strokes[i]
            guard stroke.tool != .eraser, stroke.count > 0 else { continue }
            let box = stroke.coverageBounds
            guard box.insetBy(dx: -slop, dy: -slop).contains(point) else { continue }
            let cuts = ink.cuts(in: i, intersecting: box)
            // A large hit tolerance must not bring an erased stroke back.
            guard !cuts.contains(where: { $0.outline().contains(point) }) else { continue }
            let visible = stroke.outline(removing: cuts)
            if visible.contains(point) { return i }
            if slop > 0, visible.copy(strokingWithWidth: 2 * slop, lineCap: .round,
                                       lineJoin: .round, miterLimit: 1).contains(point) { return i }
        }
        return nil
    }

    /// Closed contours for selection feedback, including dots and cut edges.
    public func inkOutlines(in page: InkPage) -> [CGPath] {
        guard !strokes.isEmpty else { return [] }
        let ink = InkIndex(page)
        return strokes.compactMap { i in
            guard validStroke(i, in: page) else { return nil }
            return page.strokes[i].outline(removing: ink.cuts(in: i))
        }
    }

    public func bounds(in page: InkPage) -> CGRect {
        var result = CGRect.null
        for object in page.objects where objectIDs.contains(object.id) {
            result = result.union(object.frame)
        }
        guard !strokes.isEmpty else { return result }
        let ink = InkIndex(page)
        for i in strokes where validStroke(i, in: page) {
            result = result.union(ink.visibleBounds(i))
        }
        return result
    }

    public func clampedOffset(_ offset: CGPoint, in page: InkPage) -> CGPoint {
        let box = bounds(in: page)
        guard !box.isNull else { return .zero }
        // Round only once, using the same 1/16-point grid as packed ink samples.
        // A group that already straddles an edge may move back onto the paper.
        func limit(_ value: CGFloat, low: CGFloat, high: CGFloat) -> CGFloat {
            let lower = min(0, low), upper = max(0, high)
            if strokes.isEmpty { return min(upper, max(lower, value)) }
            return min(floor(upper * 16), max(ceil(lower * 16), (value * 16).rounded())) / 16
        }
        return CGPoint(x: limit(offset.x, low: -box.minX, high: page.canvasSize.width - box.maxX),
                       y: limit(offset.y, low: -box.minY, high: page.canvasSize.height - box.maxY))
    }

    /// Returns updated indices if ink had to move above a later eraser.
    @discardableResult public func move(by offset: CGPoint, in page: inout InkPage) -> DrawingSelection {
        let delta = clampedOffset(offset, in: page)
        guard delta != .zero else { return self }
        for i in page.objects.indices where objectIDs.contains(page.objects[i].id) {
            page.objects[i].frame.origin.x += delta.x
            page.objects[i].frame.origin.y += delta.y
        }
        guard !strokes.isEmpty else { return self }
        let indices = strokes.filter { validStroke($0, in: page) }.sorted()
        // Preserve the original stacking order unless a page-wide eraser could
        // erase moved content at its destination. In that case put the ink back
        // on top with its original cuts, leaving the rest of the page untouched.
        if let first = indices.first, page.strokes[(first + 1)...].contains(where: { $0.tool == .eraser }) {
            let ink = InkIndex(page)
            let moved = indices.map { ink.translated($0, by: delta) }
            removeSelectedInk(in: &page)
            let start = page.strokes.count
            page.strokes.append(contentsOf: moved)
            return DrawingSelection(objectIDs: objectIDs, strokes: Set(start..<page.strokes.count))
        }
        for i in indices { page.strokes[i] = page.strokes[i].translated(by: delta) }
        return self
    }

    public func delete(in page: inout InkPage) {
        page.objects.removeAll { objectIDs.contains($0.id) }
        removeSelectedInk(in: &page)
    }

    private func removeSelectedInk(in page: inout InkPage) {
        guard !strokes.isEmpty else { return }
        page.strokes = page.strokes.enumerated().compactMap { i, stroke in
            strokes.contains(i) && stroke.tool != .eraser ? nil : stroke
        }
    }

    @discardableResult public func duplicate(in page: inout InkPage) -> DrawingSelection {
        let box = bounds(in: page)
        guard !box.isNull else { return DrawingSelection() }
        let proposed = CGPoint(x: box.maxX + 28 > page.canvasSize.width ? -28 : 28,
                               y: box.maxY + 28 > page.canvasSize.height ? -28 : 28)
        let delta = clampedOffset(proposed, in: page)
        var result = DrawingSelection()
        for var copy in page.objects where objectIDs.contains(copy.id) {
            copy.id = UUID()
            copy.frame = copy.frame.offsetBy(dx: delta.x, dy: delta.y)
            result.objectIDs.insert(copy.id)
            page.objects.append(copy)
        }
        if !strokes.isEmpty {
            let ink = InkIndex(page)
            for i in strokes.filter({ validStroke($0, in: page) }).sorted() {
                result.strokes.insert(page.strokes.count)
                page.strokes.append(ink.translated(i, by: delta))
            }
        }
        return result
    }

    private func validStroke(_ i: Int, in page: InkPage) -> Bool {
        page.strokes.indices.contains(i) && page.strokes[i].tool != .eraser && page.strokes[i].count > 0
    }
}

private struct InkIndex {
    private let strokes: [InkStroke]
    private let erasers: [(index: Int, box: CGRect)]

    init(_ page: InkPage) {
        strokes = page.strokes
        erasers = page.strokes.enumerated().compactMap { index, stroke in
            stroke.tool == .eraser ? (index, stroke.coverageBounds) : nil
        }
    }

    private func masks(after index: Int, intersecting box: CGRect? = nil) -> [InkStroke] {
        guard let last = erasers.last, last.index > index else { return [] }
        let area = box ?? strokes[index].coverageBounds
        return erasers.compactMap { $0.index > index && $0.box.intersects(area) ? strokes[$0.index] : nil }
    }

    func cuts(in index: Int, intersecting box: CGRect? = nil) -> [InkStroke] {
        (strokes[index].eraserMasks ?? []) + masks(after: index, intersecting: box)
    }

    func visibleBounds(_ index: Int) -> CGRect {
        let stroke = strokes[index]
        let box = stroke.coverageBounds
        let cuts = cuts(in: index, intersecting: box)
        guard !cuts.isEmpty else { return box }
        return stroke.outline(removing: cuts).boundingBoxOfPath
    }

    func translated(_ index: Int, by offset: CGPoint) -> InkStroke {
        strokes[index].translated(by: offset, masks: masks(after: index))
    }
}

private extension InkStroke {
    private var dotBounds: CGRect {
        let dot = self[0]
        return CGRect(origin: dot.location, size: .zero).insetBy(dx: -dot.width / 2, dy: -dot.width / 2)
    }

    var coverageBounds: CGRect {
        if count == 1 { return dotBounds }
        return runs.reduce(CGRect.null) { box, run in
            box.union(run.path.boundingBoxOfPath.insetBy(dx: -run.width / 2, dy: -run.width / 2))
        }
    }

    func outline(removing cuts: [InkStroke] = []) -> CGPath {
        var path = filledPath()
        for cut in cuts { path = path.subtracting(cut.filledPath()) }
        return path
    }

    private func filledPath() -> CGPath {
        if count == 1 { return CGPath(ellipseIn: dotBounds, transform: nil) }
        let path = CGMutablePath()
        for run in runs {
            path.addPath(run.path.copy(strokingWithWidth: run.width,
                                       lineCap: .round, lineJoin: .round, miterLimit: 1))
        }
        return path
    }
}
