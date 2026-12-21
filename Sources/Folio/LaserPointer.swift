import AppKit

/// A display-only overlay. Ink, the note's undo history and the PDF renderer
/// have no dependency on the pointer, even while a trail is visible.
@MainActor
final class LaserPointer: NSView {
    // Keep the cursor centered on the glow without a crosshair obscuring it.
    static let cursor: NSCursor = {
        let image = NSImage(size: NSSize(width: 8, height: 8), flipped: false) { rect in
            NSColor.white.setFill()
            NSBezierPath(ovalIn: rect.insetBy(dx: 2, dy: 2)).fill()
            return true
        }
        return NSCursor(image: image, hotSpot: NSPoint(x: 4, y: 4))
    }()

    private struct Sample {
        var position: CGPoint
        var timestamp: TimeInterval
        var startsPath: Bool
    }
    private var samples: [Sample] = []
    private var head: CGPoint?
    private var timer: Timer?
    private var pressed = false
    var rgb = 0xF32440 { didSet { if oldValue != rgb { needsDisplay = true } } }
    var duration: TimeInterval = 1.2

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { false }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if newWindow == nil { clear() }
        super.viewWillMove(toWindow: newWindow)
    }

    func hover(at point: CGPoint?) {
        guard head != point else { return }
        head = point
        needsDisplay = true
    }

    func start(at point: CGPoint) {
        pressed = true
        append(point, start: true)
    }

    func drag(to point: CGPoint) {
        if pressed { append(point, start: false) }
    }

    func end(at point: CGPoint) {
        drag(to: point)
        pressed = false
        if !visibleRect.contains(point) { hover(at: nil) }
    }

    func clear() {
        timer?.invalidate()
        timer = nil
        pressed = false
        head = nil
        samples.removeAll(keepingCapacity: true)
        needsDisplay = true
    }

    private func append(_ point: CGPoint, start: Bool) {
        head = point
        let time = ProcessInfo.processInfo.systemUptime
        if !start, let last = samples.last, hypot(last.position.x - point.x, last.position.y - point.y) < 1 {
            samples[samples.count - 1].timestamp = time
        } else {
            samples.append(Sample(position: point, timestamp: time, startsPath: start))
        }
        needsDisplay = true
        if timer == nil {
            let next = Timer(timeInterval: 1 / 60, repeats: true) { [weak self] timer in
                MainActor.assumeIsolated {
                    guard let self else { timer.invalidate(); return }
                    self.tick()
                }
            }
            RunLoop.main.add(next, forMode: .common)
            timer = next
        }
    }

    private func tick() {
        let cutoff = ProcessInfo.processInfo.systemUptime - duration
        let expired = samples.prefix { $0.timestamp < cutoff }.count
        if expired > 0 { samples.removeFirst(expired) }
        needsDisplay = true
        if samples.isEmpty {
            timer?.invalidate()
            timer = nil
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        let color = CGColor(srgbRed: CGFloat((rgb >> 16) & 255) / 255,
                            green: CGFloat((rgb >> 8) & 255) / 255,
                            blue: CGFloat(rgb & 255) / 255, alpha: 1)
        let now = ProcessInfo.processInfo.systemUptime
        context.saveGState()
        defer { context.restoreGState() }
        context.setLineCap(.round)
        context.setLineJoin(.round)

        // Group successive points by opacity to draw a soft, tapering trail
        // without producing dark dots at each sampled point.
        var paths = [Int: CGMutablePath]()
        for (i, sample) in samples.enumerated() {
            let life = 1 - (now - sample.timestamp) / duration
            guard life > 0 else { continue }
            let band = Int(ceil(min(1, life) * 20))
            let path = paths[band, default: CGMutablePath()]
            let start = (i == 0 || sample.startsPath) ? sample.position : samples[i - 1].position
            if path.isEmpty || path.currentPoint != start { path.move(to: start) }
            path.addLine(to: sample.position)
            paths[band] = path
        }
        for band in paths.keys.sorted() {
            guard let path = paths[band] else { continue }
            let fade = CGFloat(band) / 20
            context.setStrokeColor(color)
            context.setAlpha(0.15 * fade)
            context.setLineWidth(5 + fade * 6)
            context.addPath(path)
            context.strokePath()
            context.setAlpha(0.92 * fade)
            context.setLineWidth(1.7 + 2.3 * fade)
            context.addPath(path)
            context.strokePath()
        }
        if let head {
            context.setAlpha(1)
            let radius: CGFloat = pressed ? 9 : 7
            context.setShadow(offset: .zero, blur: 9, color: color)
            context.setFillColor(color)
            context.fillEllipse(in: CGRect(origin: head, size: .zero).insetBy(dx: -radius, dy: -radius))
            context.setShadow(offset: .zero, blur: 0, color: nil)
            context.setFillColor(CGColor(gray: 1, alpha: 1))
            context.fillEllipse(in: CGRect(origin: head, size: .zero).insetBy(dx: -2.8, dy: -2.8))
        }
    }
}
