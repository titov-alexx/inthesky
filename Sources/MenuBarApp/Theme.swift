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

extension Aircraft {
    /// Status colour: green while cruising, amber while changing altitude, grey on the ground.
    var statusColor: Color {
        if onGround { return Color.secondary }
        return phase == .cruising ? Theme.green : Theme.amber
    }

    var statusLabel: String { onGround ? "On the ground" : phase.label }
}

extension FlightPhase {
    /// Phase is told by the icon shape alone; colour is reserved for the followed flight.
    var tint: Color { .secondary }
}

/// Flat row background: no card, no border. A followed row gets a green bar on its left edge; hover raises it slightly.
struct CardStyle: ViewModifier {
    var highlight = false
    var hovering = false

    func body(content: Content) -> some View {
        content
            .background(hovering ? Theme.cardFill : Color.clear)
            .overlay(alignment: .leading) {
                if highlight { Rectangle().fill(Theme.green).frame(width: 3) }   // marks the followed flight
            }
            .contentShape(Rectangle())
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
                Capsule().fill(Color.primary.opacity(0.16))
                Capsule().fill(accent ? AnyShapeStyle(Theme.progress) : AnyShapeStyle(Color.primary.opacity(0.85)))
                    .frame(width: max(4, geo.size.width * value))
            }
        }
        .frame(height: 4)
    }
}

/// Flat text tabs with a sliding underline.
struct TabPicker: View {
    @Binding var selection: Int
    let items: [(title: String, symbol: String, tint: Color)]
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 0) {
            ForEach(items.indices, id: \.self) { i in
                let on = selection == i
                VStack(spacing: 7) {
                    Label(items[i].title, systemImage: items[i].symbol)
                        .font(.callout.weight(.medium))
                        .foregroundStyle(on ? Color.primary : .secondary)
                    ZStack {
                        Rectangle().fill(Color.clear).frame(height: 2)
                        if on {
                            Rectangle().fill(Color.primary).frame(height: 2)
                                .matchedGeometryEffect(id: "underline", in: ns)
                        }
                    }
                }
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
                .pointerCursor(refresh: on)
                .onTapGesture { withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { selection = i } }
            }
        }
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.hairline).frame(height: 1) }
    }
}

/// Pointing-hand cursor while the mouse is over the view. Pushes and pops are kept balanced,
/// and the cursor is re-applied when `refresh` changes (a card resizing under a still mouse).
private struct PointerCursor: ViewModifier {
    let enabled: Bool
    let refresh: Bool
    @State private var pushed = false

    func body(content: Content) -> some View {
        content
            .onHover { inside in
                guard enabled else { return }
                if inside && !pushed { NSCursor.pointingHand.push(); pushed = true }
                else if !inside && pushed { NSCursor.pop(); pushed = false }
            }
            .onChange(of: refresh) { _ in
                guard pushed else { return }
                DispatchQueue.main.async { NSCursor.pointingHand.set() }
            }
            .onDisappear { if pushed { NSCursor.pop(); pushed = false } }
    }
}

extension View {
    func pointerCursor(_ enabled: Bool = true, refresh: Bool = false) -> some View {
        modifier(PointerCursor(enabled: enabled, refresh: refresh))
    }
}
