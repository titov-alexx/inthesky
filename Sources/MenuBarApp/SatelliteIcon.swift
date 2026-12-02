import SwiftUI

/// A small satellite (body, two solar panels, dish), since SF Symbols has no satellite glyph.
struct SatelliteShape: Shape {
    func path(in rect: CGRect) -> Path {
        let s = min(rect.width, rect.height) / 24
        let ox = rect.midX - 12 * s, oy = rect.midY - 12 * s
        func r(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
            CGRect(x: ox + x * s, y: oy + y * s, width: w * s, height: h * s)
        }
        var p = Path()
        p.addRoundedRect(in: r(9, 9, 6, 6), cornerSize: CGSize(width: s, height: s))      // body
        p.addRect(r(1, 8.5, 6.5, 7)); p.addRect(r(16.5, 8.5, 6.5, 7))                          // solar panels
        p.addRect(r(7.5, 11.3, 1.5, 1.4)); p.addRect(r(15, 11.3, 1.5, 1.4))                // struts
        p.addRect(r(11.3, 15, 1.4, 2.4))                                                    // dish stem
        p.addEllipse(in: r(9.2, 17.4, 5.6, 2.8))                                            // dish
        // Panel seams, cut out with the even-odd rule.
        p.addRect(r(3.8, 8.5, 0.9, 7)); p.addRect(r(19.3, 8.5, 0.9, 7))
        let c = CGPoint(x: rect.midX, y: rect.midY)
        return p.applying(CGAffineTransform(translationX: c.x, y: c.y).rotated(by: -.pi / 4).translatedBy(x: -c.x, y: -c.y))
    }
}

/// Target icon: the custom satellite for "custom.satellite", an SF Symbol for everything else.
struct TargetIcon: View {
    let symbol: String

    var body: some View {
        if symbol == "custom.satellite" {
            SatelliteShape().fill(style: FillStyle(eoFill: true))
                .frame(width: 18, height: 18)
        } else {
            Image(systemName: symbol)
        }
    }
}
