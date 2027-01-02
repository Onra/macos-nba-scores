import SwiftUI

// The app's own names for a few of SwiftUI's styles, in one place.
extension PrimitiveButtonStyle where Self == PlainButtonStyle {
    /// A button that draws only what it is given.
    static var flat: PlainButtonStyle { .plain }
}

extension PrimitiveButtonStyle where Self == GlassButtonStyle {
    /// A button in a capsule of glass.
    static var pill: GlassButtonStyle { .glass }
}

extension PrimitiveButtonStyle where Self == GlassProminentButtonStyle {
    static var pillProminent: GlassProminentButtonStyle { .glassProminent }
}

extension View {
    /// A page over the one on screen: a sheet.
    func panel<Content: View>(isPresented: Binding<Bool>, @ViewBuilder content: @escaping () -> Content) -> some View {
        sheet(isPresented: isPresented, content: content)
    }

    func panel<Item: Identifiable, Content: View>(item: Binding<Item?>, @ViewBuilder content: @escaping (Item) -> Content) -> some View {
        sheet(item: item, content: content)
    }
}
