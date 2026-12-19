import SwiftUI

private extension NSColor {
    convenience init(hex: Int) {
        self.init(srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat(hex >> 8 & 255) / 255,
                  blue: CGFloat(hex & 255) / 255, alpha: 1)
    }
}

extension Color {
    init(_ day: Int, _ night: Int) {
        self.init(nsColor: NSColor(name: nil) { appearance in
            NSColor(hex: appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? night : day)
        })
    }
    static let paper = Color(0xFFFEFB, 0x222221)
    static let column = Color(0xFBFAF7, 0x272625)
    static let shelf = Color(0xF4F1EA, 0x302E2C)
    static let ink = Color(0x292724, 0xF2EEE9)
    static let quiet = Color(0x696761, 0xBAB6AF)
    static let faint = Color(0x837F77, 0xABA59C)
    static let line = Color(0xE6E2DB, 0x41403E)
    static let clay = Color(0xC15432, 0xF59572)
    static let softClay = Color(0xF7E4D8, 0x563B32)
    static let selectedPage = Color(0xFBEDE3, 0x49352D)
    static let hover = Color.primary.opacity(0.055)
}

struct Rule: View {
    var vertical = false
    @Environment(\.displayScale) private var scale
    var body: some View {
        Color.line.frame(width: vertical ? 1 / scale : nil, height: vertical ? nil : 1 / scale)
            .accessibilityHidden(true)
    }
}

struct HoverSurface: ViewModifier {
    @State private var inside = false
    var fill: Color = .clear
    var radius: CGFloat = 7
    func body(content: Content) -> some View {
        content.background {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(fill).overlay(RoundedRectangle(cornerRadius: radius).fill(inside ? Color.hover : .clear))
        }
        .contentShape(Rectangle())
        .onHover { inside = $0 }
    }
}

struct ToolIcon: View {
    let symbol: String
    var selected = false
    var size: CGFloat = 15
    var width: CGFloat = 30
    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size, weight: .medium))
            .foregroundStyle(selected ? Color.clay : Color.quiet)
            .frame(width: width, height: 29)
            .modifier(HoverSurface(fill: selected ? .softClay : .clear, radius: 6))
    }
}

struct ToolButton: View {
    let symbol: String
    let title: String
    var selected = false
    var size: CGFloat = 15
    var width: CGFloat = 30
    let action: () -> Void
    init(_ symbol: String, _ title: String, selected: Bool = false, size: CGFloat = 15,
         width: CGFloat = 30, action: @escaping () -> Void) {
        self.symbol = symbol
        self.title = title
        self.selected = selected
        self.size = size
        self.width = width
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            ToolIcon(symbol: symbol, selected: selected, size: size, width: width)
        }
        .buttonStyle(.plain).help(title).accessibilityLabel(title)
    }
}

struct TerracottaButton: ButtonStyle {
    @State private var inside = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.white)
            .padding(.horizontal, 12).frame(height: 37)
            .background {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Color(0xC45632, 0xBF5432))
                    .brightness(configuration.isPressed ? -0.08 : (inside ? 0.04 : 0))
                    .shadow(color: .black.opacity(0.08), radius: 1.5, y: 1)
            }
            .contentShape(Rectangle())
            .onHover { inside = $0 }
    }
}

extension View {
    func iconMenu(_ label: String) -> some View {
        self.menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel(label)
            .help(label)
    }
}

struct Caption: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text.uppercased()).tracking(1.1)
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundStyle(Color.faint)
    }
}

enum Resources {
    static func image(_ name: String) -> NSImage? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "png") else { return nil }
        return NSImage(contentsOf: url)
    }
    static let landscape = image("Landscape")
    static let logo = image("Folio")
}
