import SwiftUI
import FolioCore

struct DrawingDesk: View {
    @EnvironmentObject private var book: Notebook
    @StateObject private var session: DrawingSession
    @State private var tool = InkStroke.Tool.pen
    @AppStorage("ink.pen") private var pen = 0x24282E
    @AppStorage("ink.highlighter") private var marker = 0xFFC521
    @AppStorage("ink.penWidth") private var penWidth = 3.5
    @AppStorage("ink.markerWidth") private var markerWidth = 24.0
    @AppStorage("ink.eraserWidth") private var eraserWidth = 30.0
    // A nil zoom fits the current PDF to the available window, even after a slide rotation.
    @State private var zoom: CGFloat?
    @State private var jumpToPage = false
    @State private var pageNumber = ""
    @FocusState private var pageFieldFocused: Bool
    @AppStorage("ink.autoShape") private var autoShape = true
    @AppStorage("ink.laserColor") private var laserColor = 0xF32440
    @AppStorage("ink.laserDuration") private var laserDuration = 1.2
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
        if session.mode == .laser { return $laserColor }
        if session.mode == .text || session.selected?.text != nil {
            return Binding(get: { session.selected?.color ?? session.textColor }, set: { session.updateTextStyle(color: $0) })
        }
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
                let size = session.page.canvasSize
                let area = geometry.size
                let available = max(1, area.width - 32)
                let height = max(1, area.height - 38)
                let fit = min(1, max(1, height - 32) / available * size.width / size.height)
                let minimum = session.page.pdf == nil ? 1 : fit
                let factor = max(minimum, zoom ?? minimum)
                let width = available * factor
                VStack(spacing: 9) {
                    ScrollView([.vertical, .horizontal]) {
                        InkCanvas(session: session, brush: brush, readOnly: readOnly,
                                  autoShape: autoShape, filled: filled,
                                  laserColor: laserColor, laserDuration: laserDuration)
                            .frame(width: width, height: width * size.height / size.width)
                            .shadow(color: .black.opacity(0.13), radius: 3, y: 1)
                            .padding(16)
                            .frame(minWidth: area.width, minHeight: height)
                    }
                    .id(session.page.id)
                    .background(Color(0xEDEAE4, 0x363532), in: RoundedRectangle(cornerRadius: 9))
                    .clipShape(RoundedRectangle(cornerRadius: 9))
                    navigation(width: area.width, factor: factor, minimum: minimum)
                }
            }
        }
        .onChange(of: session.page.pdf?.documentID) { _, next in
            if next != nil { zoom = nil }
        }
        .alert("Delete this drawing page?", isPresented: $confirmDelete) {
            Button("Delete Page", role: .destructive) { session.deletePage() }
            Button("Cancel", role: .cancel) {}
        } message: { Text("Your typed note and other pages will stay in place.") }
    }

    private var tools: some View {
        VStack(spacing: 3) {
            GeometryReader { area in
                toolRow(width: area.size.width)
            }.frame(height: 29)
            Rule()
            HStack(spacing: 5) { contextTools }.frame(height: 29)
        }
        .padding(.horizontal, 7).padding(.vertical, 5)
        .background(Color(0xF6F4EF, 0x302F2D), in: RoundedRectangle(cornerRadius: 9))
    }

    private func toolRow(width: CGFloat) -> some View {
        HStack(spacing: width >= 452 ? 2 : 0) {
            ToolButton("cursorarrow", "Select, Move and Resize (V)", selected: session.mode == .select) {
                session.choose(.select)
            }
            inkTool("pencil.tip", "Pen", .pen)
            inkTool("highlighter", "Highlighter", .highlighter)
            inkTool("eraser", "Eraser", .eraser)
            split
            namedTool("textformat", "Text", visible: width >= 560,
                      selected: session.mode == .text, help: "Add a Text Box (T)") {
                session.choose(.text)
            }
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
            namedTool("wand.and.stars", width >= 600 ? "Auto Shapes" : "Auto", visible: width >= 495,
                      selected: autoShape, help: "Auto Shapes · Straighten pen strokes and smooth sine waves") {
                autoShape.toggle()
            }
            .accessibilityLabel("Auto Shapes")
            .accessibilityValue(autoShape ? "On" : "Off")
            namedTool("dot.scope", "Laser", visible: width >= 460,
                      selected: session.mode == .laser, help: "Laser Pointer (L)") {
                session.toggleLaser()
            }
            Spacer(minLength: 1)
            ToolButton("arrow.uturn.backward", "Undo (⌘Z)") { session.history.undo() }
                .disabled(!session.history.canUndo || session.draft != nil)
            ToolButton("arrow.uturn.forward", "Redo (⇧⌘Z)") { session.history.redo() }
                .disabled(!session.history.canRedo || session.draft != nil)
            pageOptions
        }
    }

    private func namedTool(_ icon: String, _ label: String, visible: Bool, selected: Bool, help: String,
                           action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 14, weight: .medium))
                if visible { Text(label).font(.system(size: 12, weight: .medium)).fixedSize() }
            }
            .foregroundStyle(selected ? Color.clay : Color.quiet)
            .padding(.horizontal, visible ? 7 : 0).frame(minWidth: 30, minHeight: 29)
            .modifier(HoverSurface(fill: selected ? .softClay : .clear))
        }.buttonStyle(.plain).accessibilityLabel(help).help(help)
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
            if let pdf = session.page.pdf {
                Text(pdf.fileName + " · Page " + String(pdf.pageNumber))
            } else {
                Picker("Paper", selection: Binding(get: { session.page.paper }, set: { paper in
                    session.canvas?.finishText()
                    session.edit { $0.paper = paper }
                })) {
                    ForEach(InkPage.Paper.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }.pickerStyle(.inline)
            }
            Divider()
            Button("Import PDF…", systemImage: "doc.badge.plus") {
                book.choosePDF(into: session)
            }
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
        } else if session.mode == .laser {
            palette
            Picker("Trail", selection: $laserDuration) {
                Text("Short").tag(0.6)
                Text("Medium").tag(1.2)
                Text("Long").tag(2.5)
            }.frame(width: 136).help("How long the laser trail stays visible")
            hint("Drag to point. Esc to exit.")
        } else if session.mode == .text {
            textTools
            if session.draft == nil {
                hint("Click on the page to type.")
            } else {
                Spacer(minLength: 0)
                Button("Cancel") { session.canvas?.cancelText() }.buttonStyle(.plain).help("Cancel (Esc)")
                Button("Done") { session.canvas?.finishText() }.buttonStyle(.borderedProminent)
                    .controlSize(.small).help("Finish Text (⌘Return)")
            }
        } else if session.mode == .select {
            selectionTools
        } else {
            if tool != .eraser { palette }
            widthButton
            if let shape = currentShape {
                if shape.canFill {
                    ToolButton("paintbrush.fill", "Fill Shape", selected: filled) { filled.toggle() }
                }
                hint("Click or drag to add " + (shape == .ellipse || shape == .arrow ? "an " : "a ") + shape.displayName.lowercased() + ".")
            } else if tool == .pen && autoShape {
                hint("Draw a shape, line or sine wave in one stroke.")
            } else if tool == .eraser {
                hint("Erase ink. Use Select to delete objects.")
            } else {
                Spacer()
            }
        }
    }

    @ViewBuilder private var textTools: some View {
        let size = session.selected?.fontSize ?? session.textSize
        let bold = session.selected?.bold ?? session.textBold
        palette
        Menu {
            ForEach([12, 16, 20, 24, 28, 32, 36, 42, 48, 56, 64, 72, 96], id: \.self) { points in
                Button("\(points) pt") { session.updateTextStyle(size: CGFloat(points)) }
            }
        } label: {
            Text("\(Int(size)) pt").monospacedDigit()
        }.frame(width: 66).accessibilityLabel("Text Size")
        ToolButton("bold", "Bold Text", selected: bold, size: 13) {
            session.updateTextStyle(bold: !bold)
        }
    }

    @ViewBuilder private var selectionTools: some View {
        if session.selection.isEmpty {
            hint("Click or drag around ink and objects. Shift-click to add or remove.")
        } else {
            if let item = session.selected {
                if let shape = item.shape {
                    palette
                    widthButton
                    if shape.canFill {
                        ToolButton("paintbrush.fill", "Fill Shape", selected: item.filled) {
                            session.changeSelection { $0.filled.toggle() }
                        }
                    }
                    if shape == .sine {
                        Menu {
                            ForEach([0.5, 1, 1.5, 2, 2.5, 3, 4, 5, 6, 8], id: \.self) { cycles in
                                Button(cycles.formatted() + (cycles == 1 ? " cycle" : " cycles")) {
                                    session.changeSelection { $0.waveCycles = cycles }
                                }
                            }
                        } label: { Text("Cycles") }.frame(width: 77).help("Sine Wave Cycles")
                    }
                } else if item.text != nil {
                    textTools
                    ToolButton("square.and.pencil", "Edit Text") { session.canvas?.editText(item) }
                } else {
                    Text(item.name).foregroundStyle(Color.quiet).padding(.leading, 7)
                }
            } else {
                Text(session.selection.count == 1 ? "Ink stroke" : "\(session.selection.count) selected")
                    .foregroundStyle(Color.quiet).padding(.leading, 7)
            }
            Spacer(minLength: 0)
            if session.selection.strokes.isEmpty {
                ToolButton("square.3.layers.3d.top.filled", "Bring to Front") { session.arrange(front: true) }
                ToolButton("square.3.layers.3d.bottom.filled", "Send to Back") { session.arrange(front: false) }
            }
            ToolButton("plus.square.on.square", "Duplicate Selection") { session.duplicateSelection() }
            ToolButton("trash", "Delete Selection") { session.deleteSelection() }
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
        let colors = session.mode == .laser ? [0xF32440, 0x10BD71, 0x1E77FF, 0xAC3DFE]
            : tool == .highlighter && session.mode == .ink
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

    private func navigation(width: CGFloat, factor: CGFloat, minimum: CGFloat) -> some View {
        HStack(spacing: 3) {
            ToolButton("chevron.left", "Previous Page", size: 12) { session.go(-1) }.disabled(session.index == 0)
            Button {
                pageNumber = ""
                jumpToPage = true
            } label: {
                Text("Page \(session.index + 1) of \(session.pages.count)")
                    .monospacedDigit().fixedSize().padding(.horizontal, 4).frame(height: 29)
                    .modifier(HoverSurface())
            }
            .buttonStyle(.plain).help("Go to Page · Use ← or → to turn pages")
            .popover(isPresented: $jumpToPage) { pageJump }
            ToolButton("chevron.right", "Next Page", size: 12) { session.go(1) }
                .disabled(session.index + 1 == session.pages.count)
            if !readOnly {
                ToolButton("plus.rectangle.on.rectangle", "Add Page") { session.addPage() }
                namedTool("doc.badge.plus", "Import PDF", visible: width >= 450, selected: false,
                          help: "Import PDF into This Drawing…") {
                    book.choosePDF(into: session)
                }
            }
            Spacer(minLength: 0)
            if let pdf = session.page.pdf {
                if width >= 610 {
                    Text(pdf.fileName).lineLimit(1).truncationMode(.middle)
                        .help(pdf.fileName + " · PDF page " + String(pdf.pageNumber))
                    split
                }
                ToolButton("arrow.down.right.and.arrow.up.left", "Fit Page", selected: zoom == nil, size: 13) {
                    zoom = nil
                }
            }
            ToolButton("minus.magnifyingglass", "Zoom Out") {
                let next = factor - 0.25
                zoom = next <= minimum ? nil : next
            }.disabled(factor <= minimum)
            Button(Double(factor).formatted(.percent.precision(.fractionLength(0)))) {
                zoom = 1
            }.buttonStyle(.plain).help("Fit Width").frame(width: 44)
            ToolButton("plus.magnifyingglass", "Zoom In") {
                zoom = min(4, factor + 0.25)
            }.disabled(factor >= 4)
        }.font(.system(size: 12)).foregroundStyle(Color.quiet).frame(height: 29)
    }

    private var pageJump: some View {
        let number = Int(pageNumber)
        let valid = number.map { (1...session.pages.count).contains($0) } ?? false
        return VStack(alignment: .leading, spacing: 10) {
            Text("Go to Page").font(.headline)
            if let pdf = session.page.pdf {
                Text(pdf.fileName + " · PDF page " + String(pdf.pageNumber))
                    .lineLimit(2).font(.caption).foregroundStyle(Color.quiet)
            }
            HStack {
                TextField("1 – \(session.pages.count)", text: $pageNumber)
                    .textFieldStyle(.roundedBorder).focused($pageFieldFocused)
                    .accessibilityLabel("Page Number")
                Button("Go") {
                    guard valid, let number else { return }
                    jumpToPage = false
                    session.go(number - 1 - session.index)
                }.keyboardShortcut(.defaultAction).disabled(!valid)
            }
        }
        .padding(16).frame(width: 224)
        .onAppear { pageFieldFocused = true }
    }
}
