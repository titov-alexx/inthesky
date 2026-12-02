import SwiftUI

private struct ContentHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

/// A scroll view that is exactly as tall as its content, up to a maximum, after which it scrolls.
/// Lets the menu bar popover grow and shrink as rows expand or the list changes.
struct FittingScroll<Content: View>: View {
    var maxHeight: CGFloat = FittingScroll.defaultMax
    @ViewBuilder var content: () -> Content
    @State private var height: CGFloat = 60

    /// Leave room for the menu bar, the header and the footer on small screens.
    static var defaultMax: CGFloat {
        let screen = NSScreen.main?.visibleFrame.height ?? 800
        return min(620, screen - 220)
    }

    var body: some View {
        ScrollView {
            content()
                .frame(maxWidth: .infinity)
                .background(ThinScroller())
                .background(GeometryReader { g in
                    Color.clear.preference(key: ContentHeightKey.self, value: g.size.height)
                })
        }
        .frame(height: min(max(height, 1), maxHeight))
        .onPreferenceChange(ContentHeightKey.self) { height = $0 }
    }
}

/// SwiftUI cannot size the scroll bar, so shrink the enclosing NSScrollView's scroller.
/// Placed inside the scrolled content so `enclosingScrollView` finds the right one.
private struct ThinScroller: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { NSView() }

    func updateNSView(_ view: NSView, context: Context) {
        DispatchQueue.main.async {
            guard let sv = view.enclosingScrollView else { return }
            sv.scrollerStyle = .overlay
            sv.verticalScroller?.controlSize = .mini
            sv.horizontalScroller?.controlSize = .mini
        }
    }
}
