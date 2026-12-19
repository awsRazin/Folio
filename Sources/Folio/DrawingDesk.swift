import SwiftUI
import FolioCore

enum DrawingMode: Equatable {
    case ink, select, shape(PageShape)
}

/// One history per open drawing. Stroke data is shared until a page is edited.
@MainActor final class DrawingSession: ObservableObject {
    private let save: ([InkPage]) -> Void
    let history = UndoManager()
    @Published private(set) var pages: [InkPage]
    @Published private(set) var index = 0
    var page: InkPage { pages[index] }
    @Published var mode = DrawingMode.ink
    @Published var selectedID: UUID?
    @Published var correction: (id: UUID, stroke: InkStroke)?
    weak var canvas: InkView?
    var selected: PageObject? { page.objects.first { $0.id == selectedID } }

    init(pages: [InkPage], save: @escaping ([InkPage]) -> Void) {
        self.pages = pages.isEmpty ? [InkPage()] : pages
        self.save = save
        history.levelsOfUndo = 80
    }

    func go(_ step: Int) {
        if pages.indices.contains(index + step) {
            selectedID = nil
            correction = nil
            index += step
        }
    }

    func edit(_ change: (inout InkPage) -> Void) {
        var next = pages
        change(&next[index])
        guard next[index] != page else { return }
        replace(next, at: index)
    }

    func choose(_ mode: DrawingMode) {
        selectedID = nil
        correction = nil
        self.mode = mode
        canvas?.takeFocus()
    }

    func commit(_ stroke: InkStroke, autoShape: Bool) {
        if autoShape, stroke.tool == .pen, let match = ShapeRecognition.recognize(stroke) {
            let item = PageObject(.shape(match.shape), frame: match.frame, color: stroke.color, width: stroke.width)
            edit { $0.objects.append(item) }
            correction = (item.id, stroke)
        } else {
            edit { $0.strokes.append(stroke) }
        }
    }

    func keepSketch() {
        guard let correction, page.objects.contains(where: { $0.id == correction.id }) else { return }
        edit {
            $0.objects.removeAll { $0.id == correction.id }
            $0.strokes.append(correction.stroke)
        }
    }

    func insert(_ object: PageObject) {
        edit { $0.objects.append(object) }
        mode = .select
        selectedID = object.id
        canvas?.takeFocus()
    }

    func insert(_ content: PageObject.Content, size: CGSize, at point: CGPoint? = nil) {
        let center = point ?? canvas?.visibleCenter ?? CGPoint(x: 432, y: 320)
        var item = PageObject(content, frame: CGRect(origin: .zero, size: size))
        item.move(to: CGPoint(x: center.x - size.width / 2, y: center.y - size.height / 2))
        insert(item)
    }

    func insertImage(_ image: NSImage, at point: CGPoint? = nil) {
        guard let data = FolioImage.encoded(image) else { NSSound.beep(); return }
        let factor = min(1, 440 / image.size.width, 460 / image.size.height)
        insert(.image(data), size: CGSize(width: image.size.width * factor,
                                         height: image.size.height * factor), at: point)
    }

    func changeSelection(_ update: (inout PageObject) -> Void) {
        guard let i = page.objects.firstIndex(where: { $0.id == selectedID }) else { return }
        edit { update(&$0.objects[i]) }
    }

    func duplicateSelection() {
        guard var copy = selected else { return }
        copy.id = UUID()
        let frame = copy.frame
        copy.move(to: CGPoint(x: frame.minX + (frame.maxX + 28 > InkPage.size.width ? -28 : 28),
                              y: frame.minY + (frame.maxY + 28 > InkPage.size.height ? -28 : 28)))
        insert(copy)
    }

    func deleteSelection() {
        guard let id = selectedID else { return }
        edit { $0.objects.removeAll { $0.id == id } }
    }

    func arrange(front: Bool) {
        guard let id = selectedID, let i = page.objects.firstIndex(where: { $0.id == id }) else { return }
        edit {
            let item = $0.objects.remove(at: i)
            $0.objects.insert(item, at: front ? $0.objects.count : 0)
        }
    }

    func addPage() {
        replace(pages + [InkPage(paper: page.paper)], at: pages.count)
    }

    func deletePage() {
        var next = pages
        next.remove(at: index)
        if next.isEmpty { next.append(InkPage()) }
        replace(next, at: min(index, next.count - 1))
    }

    private func replace(_ next: [InkPage], at position: Int) {
        let previous = pages
        let previousIndex = index
        history.registerUndo(withTarget: self) { session in
            session.replace(previous, at: previousIndex)
        }
        correction = nil
        if !next[position].objects.contains(where: { $0.id == selectedID }) { selectedID = nil }
        // Keep the current index valid while publishing a shorter array.
        if index >= next.count { index = position }
        pages = next
        index = position
        let empty = next.count == 1 && next[0].strokes.isEmpty && next[0].objects.isEmpty && next[0].paper == .lined
        save(empty ? [] : next)
    }
}

struct DrawingDesk: View {
    @EnvironmentObject private var book: Notebook
    @StateObject private var session: DrawingSession
    @State private var tool = InkStroke.Tool.pen
    @AppStorage("ink.pen") private var pen = 0x24282E
    @AppStorage("ink.highlighter") private var marker = 0xFFC521
    @AppStorage("ink.penWidth") private var penWidth = 3.5
    @AppStorage("ink.markerWidth") private var markerWidth = 24.0
    @AppStorage("ink.eraserWidth") private var eraserWidth = 30.0
    @State private var zoom = 1.0
    @AppStorage("ink.autoShape") private var autoShape = true
    @State private var showShapes = false
    @State private var showStickers = false
    @State private var filled = false
    @State private var showWidth = false
    @State private var confirmDelete = false
    let note: FolioNote

    init(note: FolioNote, save: @escaping ([InkPage]) -> Void) {
        self.note = note
        _session = StateObject(wrappedValue: DrawingSession(pages: note.drawingPages ?? [], save: save))
    }

    private var readOnly: Bool { note.trashedAt != nil }
    private var color: Binding<Int> {
        if session.selected?.shape != nil {
            return Binding(get: { session.selected?.color ?? pen }, set: { rgb in
                session.changeSelection { $0.color = rgb }
            })
        }
        return tool == .highlighter ? $marker : $pen
    }
    private var thickness: Binding<Double> {
        if session.selected?.shape != nil {
            return Binding(get: { session.selected.map { Double($0.width) } ?? penWidth }, set: { width in
                session.changeSelection { $0.width = width }
            })
        }
        switch tool {
        case .pen: return $penWidth
        case .highlighter: return $markerWidth
        case .eraser: return $eraserWidth
        }
    }
    private var brush: InkStroke { InkStroke(tool: tool, color: color.wrappedValue, width: thickness.wrappedValue) }

    var body: some View {
        VStack(spacing: 9) {
            if readOnly {
                HStack {
                    Text("This drawing is in Trash.")
                    Spacer()
                    Button("Restore") { book.restore(note.id) }
                }
            } else {
                tools
            }
            GeometryReader { geometry in
                let width = max(1, geometry.size.width - 32) * zoom
                ScrollView([.vertical, .horizontal]) {
                    InkCanvas(session: session, brush: brush, readOnly: readOnly, autoShape: autoShape, filled: filled)
                    .frame(width: width, height: width * InkPage.size.height / InkPage.size.width)
                    .shadow(color: .black.opacity(0.13), radius: 3, y: 1)
                    .padding(16)
                }
                .id(session.page.id)
                .background(Color(0xEDEAE4, 0x363532), in: RoundedRectangle(cornerRadius: 9))
                .clipShape(RoundedRectangle(cornerRadius: 9))
            }
            navigation
        }
        .alert("Delete this drawing page?", isPresented: $confirmDelete) {
            Button("Delete Page", role: .destructive) { session.deletePage() }
            Button("Cancel", role: .cancel) {}
        } message: { Text("Your typed note and other pages will stay in place.") }
    }

    private var tools: some View {
        VStack(spacing: 3) {
            HStack(spacing: 2) {
                ToolButton("cursorarrow", "Select, Move and Resize", selected: session.mode == .select) {
                    session.choose(.select)
                }
                inkTool("pencil.tip", "Pen", .pen)
                inkTool("highlighter", "Highlighter", .highlighter)
                inkTool("eraser", "Eraser", .eraser)
                split
                ToolButton("photo", "Insert Image…") {
                    FolioImage.choose { session.insertImage($0) } error: { book.notice = $0 }
                }
                ToolButton("face.smiling", "Insert Sticker", selected: showStickers) { showStickers.toggle() }
                    .popover(isPresented: $showStickers) {
                        StickerPicker { sticker in
                            showStickers = false
                            session.insert(.sticker(sticker.rawValue), size: CGSize(width: 140, height: 140))
                        }
                    }
                ToolButton(currentShape?.symbol ?? "square.on.circle", "Shapes",
                           selected: showShapes || currentShape != nil) { showShapes.toggle() }
                    .popover(isPresented: $showShapes) {
                        ShapePicker { shape in
                            showShapes = false
                            tool = .pen
                            session.choose(.shape(shape))
                        }
                    }
                split
                Button { autoShape.toggle() } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "wand.and.stars").font(.system(size: 14))
                        ViewThatFits(in: .horizontal) {
                            Text("Auto Shapes").fixedSize()
                            Text("Auto").fixedSize()
                        }
                    }
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(autoShape ? Color.clay : Color.quiet)
                    .padding(.horizontal, 7).frame(height: 29)
                    .modifier(HoverSurface(fill: autoShape ? .softClay : .clear))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Auto Shapes")
                .accessibilityValue(autoShape ? "On" : "Off")
                .help("Auto Shapes is " + (autoShape ? "on" : "off") + ". Draw a closed shape with the pen to straighten it.")
                Spacer(minLength: 1)
                ToolButton("arrow.uturn.backward", "Undo (⌘Z)") { session.history.undo() }
                    .disabled(!session.history.canUndo)
                ToolButton("arrow.uturn.forward", "Redo (⇧⌘Z)") { session.history.redo() }
                    .disabled(!session.history.canRedo)
                pageOptions
            }
            Rule()
            HStack(spacing: 5) {
                contextTools
            }.frame(height: 29)
        }
        .padding(.horizontal, 7).padding(.vertical, 5)
        .background(Color(0xF6F4EF, 0x302F2D), in: RoundedRectangle(cornerRadius: 9))
    }

    private var split: some View {
        Rule(vertical: true).frame(height: 18).padding(.horizontal, 3)
    }

    private func inkTool(_ icon: String, _ name: String, _ type: InkStroke.Tool) -> some View {
        ToolButton(icon, name, selected: session.mode == .ink && tool == type) {
            tool = type
            session.choose(.ink)
        }
    }

    private var currentShape: PageShape? {
        if case .shape(let shape) = session.mode { return shape }
        return nil
    }

    private var pageOptions: some View {
        Menu {
            Picker("Paper", selection: Binding(get: { session.page.paper }, set: { paper in
                session.edit { $0.paper = paper }
            })) {
                ForEach(InkPage.Paper.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.inline)
            Divider()
            Button("Export Drawings as PDF…", systemImage: "square.and.arrow.up") {
                book.export(note, as: .pdf)
            }.disabled(note.drawingPages == nil)
            Button("Delete Page…", systemImage: "trash", role: .destructive) { confirmDelete = true }
                .disabled(note.drawingPages == nil)
        } label: { ToolIcon(symbol: "doc.badge.gearshape") }.iconMenu("Paper and Page Options")
    }

    @ViewBuilder private var contextTools: some View {
        if let correction = session.correction,
           let match = session.page.objects.first(where: { $0.id == correction.id }) {
            Image(systemName: "wand.and.stars").foregroundStyle(Color.clay)
            Text("\(match.name) recognized").foregroundStyle(Color.quiet)
            Spacer()
            Button("Keep Sketch") { session.keepSketch() }.buttonStyle(.plain)
                .foregroundStyle(Color.clay).fontWeight(.medium)
            ToolButton("xmark", "Accept Shape", size: 11) { session.correction = nil }
        } else if session.mode == .select {
            if let selected = session.selected {
                if let shape = selected.shape {
                    palette
                    widthButton
                    if !shape.isLine {
                        ToolButton("paintbrush.fill", "Fill Shape", selected: selected.filled) {
                            session.changeSelection { $0.filled.toggle() }
                        }
                    }
                } else {
                    Text(selected.name).foregroundStyle(Color.quiet).padding(.leading, 7)
                }
                Spacer(minLength: 0)
                ToolButton("square.3.layers.3d.top.filled", "Bring to Front") { session.arrange(front: true) }
                ToolButton("square.3.layers.3d.bottom.filled", "Send to Back") { session.arrange(front: false) }
                ToolButton("plus.square.on.square", "Duplicate Object") { session.duplicateSelection() }
                ToolButton("trash", "Delete Object") { session.deleteSelection() }
            } else {
                hint("Click an image, sticker or shape to move or resize it.")
            }
        } else {
            if tool != .eraser { palette }
            widthButton
            if let shape = currentShape {
                if !shape.isLine {
                    ToolButton("paintbrush.fill", "Fill Shape", selected: filled) { filled.toggle() }
                }
                hint("Click or drag to add " + (shape == .ellipse || shape == .arrow ? "an " : "a ") + shape.rawValue + ".")
            } else if tool == .pen && autoShape {
                hint("Draw a closed shape to straighten it.")
            } else if tool == .eraser {
                hint("Erase ink. Use Select to delete objects.")
            } else {
                Spacer()
            }
        }
    }

    private func hint(_ text: String) -> some View {
        Text(text).font(.system(size: 11.5)).foregroundStyle(Color.quiet)
            .lineLimit(1).minimumScaleFactor(0.85).padding(.horizontal, 5)
            .frame(maxWidth: .infinity, alignment: .leading).help(text)
    }

    private var widthButton: some View {
        Button { showWidth.toggle() } label: {
            HStack(spacing: 4) {
                Circle().frame(width: min(15, thickness.wrappedValue), height: min(15, thickness.wrappedValue))
                    .frame(width: 16, height: 16)
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
            }.frame(width: 39, height: 29).modifier(HoverSurface())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Stroke Thickness")
        .help("Stroke Thickness")
        .popover(isPresented: $showWidth) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Thickness  ·  " + thickness.wrappedValue.formatted() + " pt").font(.headline)
                Slider(value: thickness, in: tool == .pen || session.mode != .ink ? 1...14 : 6...64, step: 0.5)
                    .accessibilityLabel("Thickness")
                if tool == .pen && session.mode == .ink {
                    Text("Pen pressure varies line width on supported tablets.").font(.caption)
                }
            }.padding(18).frame(width: 235)
        }
    }

    private var palette: some View {
        let colors = tool == .highlighter && session.mode == .ink
            ? [0xFFC521, 0xF35EAA, 0x17CE9B, 0x459CFF]
            : [0x24282E, 0x305BD1, 0xCB3C32, 0x158569]
        return HStack(spacing: 4) {
            ForEach(colors, id: \.self) { rgb in
                Button { color.wrappedValue = rgb } label: {
                    Circle().fill(Color(rgb, rgb))
                        .frame(width: 15, height: 15)
                        .overlay(Circle().stroke(.white.opacity(0.4), lineWidth: 0.7))
                        .padding(3)
                        .overlay(Circle().stroke(color.wrappedValue == rgb ? Color.clay : .clear, lineWidth: 1.5))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Ink color " + String(format: "#%06X", rgb))
            }
            ColorPicker("Custom Color", selection: Binding(get: {
                let rgb = color.wrappedValue
                return Color(rgb, rgb)
            }, set: { chosen in
                guard let rgb = NSColor(chosen).usingColorSpace(.sRGB) else { return }
                let red = Int((rgb.redComponent * 255).rounded())
                let green = Int((rgb.greenComponent * 255).rounded())
                let blue = Int((rgb.blueComponent * 255).rounded())
                color.wrappedValue = red << 16 | green << 8 | blue
            }), supportsOpacity: false)
            .labelsHidden().help("Custom Color").frame(width: 48)
        }
    }

    private var navigation: some View {
        HStack(spacing: 3) {
            ToolButton("chevron.left", "Previous Page", size: 12) { session.go(-1) }.disabled(session.index == 0)
            Text("Page \(session.index + 1) of \(session.pages.count)").monospacedDigit()
            ToolButton("chevron.right", "Next Page", size: 12) { session.go(1) }
                .disabled(session.index + 1 == session.pages.count)
            if !readOnly {
                ToolButton("plus.rectangle.on.rectangle", "Add Page") { session.addPage() }
            }
            Spacer(minLength: 0)
            ToolButton("minus.magnifyingglass", "Zoom Out") { zoom -= 0.25 }.disabled(zoom <= 1)
            Button(zoom.formatted(.percent)) { zoom = 1 }.buttonStyle(.plain)
                .help("Fit Width").frame(width: 44)
            ToolButton("plus.magnifyingglass", "Zoom In") { zoom += 0.25 }.disabled(zoom >= 3)
        }.font(.system(size: 12)).foregroundStyle(Color.quiet)
    }
}
