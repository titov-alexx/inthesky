import SwiftUI

/// Animated radar sweep shown while scanning or when no aircraft are in range.
struct RadarView: View {
    var size: CGFloat = 180
    private let color = Color.green

    var body: some View {
        TimelineView(.animation) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            let angle = (t.truncatingRemainder(dividingBy: 3.0) / 3.0) * 360
            let pulse = (t.truncatingRemainder(dividingBy: 2.0) / 2.0)

            ZStack {
                // Range rings
                ForEach(1..<4) { i in
                    Circle().stroke(color.opacity(0.25), lineWidth: 1)
                        .frame(width: size * CGFloat(i) / 3, height: size * CGFloat(i) / 3)
                }
                // Crosshair
                Rectangle().fill(color.opacity(0.2)).frame(width: 1, height: size)
                Rectangle().fill(color.opacity(0.2)).frame(width: size, height: 1)
                // Sweep trail + leading edge
                Circle()
                    .fill(AngularGradient(colors: [.clear, color.opacity(0.55)],
                                          center: .center, startAngle: .degrees(0), endAngle: .degrees(90)))
                    .frame(width: size, height: size)
                    .rotationEffect(.degrees(angle - 90))
                    .mask(Circle().frame(width: size, height: size))
                Rectangle().fill(color.opacity(0.9)).frame(width: size / 2, height: 1.5)
                    .offset(x: size / 4)
                    .rotationEffect(.degrees(angle))
                // Outer ring + center dot, with an outgoing ping
                Circle().stroke(color.opacity(0.6), lineWidth: 1.5).frame(width: size, height: size)
                Circle().stroke(color.opacity(1 - pulse), lineWidth: 1)
                    .frame(width: size * pulse, height: size * pulse)
                Circle().fill(color).frame(width: 6, height: 6)
            }
            .frame(width: size, height: size)
        }
    }
}
