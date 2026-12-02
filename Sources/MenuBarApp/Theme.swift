import SwiftUI
import AppKit

/// Colours and shared styling. Radar green is the one accent; everything else stays neutral.
enum Theme {
    private static func dynamic(dark: NSColor, light: NSColor) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
        })
    }

    private static func rgb(_ hex: UInt32) -> NSColor {
        NSColor(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }

    /// Radar green. Brighter on dark surfaces, deeper on light ones so it keeps its contrast.
    static let green = dynamic(dark: rgb(0x2EE56B), light: rgb(0x12A148))
    static let greenLow = Color(nsColor: rgb(0x1FBF55))
    static let greenHigh = Color(nsColor: rgb(0x6CFF9A))
    static let amber = dynamic(dark: rgb(0xFFB020), light: rgb(0xC77700))
    static let violet = dynamic(dark: rgb(0x7C8CFF), light: rgb(0x4B5BD6))

    static let cardFill = dynamic(dark: NSColor(white: 1, alpha: 0.06), light: NSColor(white: 0, alpha: 0.04))
    static let cardHover = dynamic(dark: NSColor(white: 1, alpha: 0.10), light: NSColor(white: 0, alpha: 0.07))
    static let hairline = dynamic(dark: NSColor(white: 1, alpha: 0.08), light: NSColor(white: 0, alpha: 0.06))

    static let progress = LinearGradient(colors: [greenLow, greenHigh], startPoint: .leading, endPoint: .trailing)
}

extension FlightPhase {
    /// Phase is told by the icon shape alone; colour is reserved for the followed flight.
    var tint: Color { .secondary }
}

/// Rounded card with a hairline border. `highlight` turns it radar green (followed / open).
struct CardStyle: ViewModifier {
    var highlight = false      // followed flight: the only green card
    var hovering = false       // hovered or open: slightly raised, still neutral

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        content
            .background(shape.fill(highlight ? Theme.green.opacity(0.07) : (hovering ? Theme.cardHover : Theme.cardFill)))
            .overlay { if highlight { shape.strokeBorder(Theme.green.opacity(0.30), lineWidth: 1) } }
            .contentShape(shape)
    }
}

extension View {
    func card(highlight: Bool = false, hovering: Bool = false) -> some View {
        modifier(CardStyle(highlight: highlight, hovering: hovering))
    }
}

/// Thin progress track filled with the green gradient.
struct FlightProgress: View {
    let value: Double
    var accent = false         // green gradient only for the followed flight

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.10))
                Capsule().fill(accent ? AnyShapeStyle(Theme.progress) : AnyShapeStyle(Color.primary.opacity(0.40)))
                    .frame(width: max(4, geo.size.width * value))
            }
        }
        .frame(height: 4)
    }
}

/// Pill-style two-way switch with a sliding highlight.
struct TabPicker: View {
    @Binding var selection: Int
    let items: [(title: String, symbol: String, tint: Color)]
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 2) {
            ForEach(items.indices, id: \.self) { i in
                let on = selection == i
                Label(items[i].title, systemImage: items[i].symbol)
                    .font(.callout.weight(.medium))
                    .foregroundStyle(on ? Color.primary : .secondary)
                    .frame(maxWidth: .infinity).padding(.vertical, 5)
                    .background {
                        if on {
                            Capsule().fill(Color.primary.opacity(0.12))
                                .matchedGeometryEffect(id: "pill", in: ns)
                        }
                    }
                    .contentShape(Capsule())
                    .onHover { inside in if inside { NSCursor.pointingHand.push() } else { NSCursor.pop() } }
                    .onTapGesture { withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { selection = i } }
            }
        }
        .padding(2)
        .background(Capsule().fill(Theme.cardFill))
    }
}
