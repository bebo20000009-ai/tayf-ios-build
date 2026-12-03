import SwiftUI

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: 1)
    }
}

extension Font {
    /// Cairo is bundled with the app. Only Regular, Bold and ExtraBold exist as real files on the
    /// app host, so lighter and medium weights map onto Regular and semibold onto Bold.
    static func cairo(_ size: CGFloat, _ name: String = "Cairo-Regular") -> Font {
        .custom(name, size: size)
    }
}

enum Theme {
    static let background = Color(hex: 0x07070F)
    static let panel = Color(hex: 0x121325)
    static let hairline = Color(hex: 0x23233A)
    static let muted = Color(hex: 0xA9AABC)
    static let accent = Color(hex: 0x7C9DFE)
    static let text = Color(hex: 0xF5F5FA)
    static let myBubble = Color(hex: 0x2B3E6E)
    static let navDiscover = Color(hex: 0x7C9DFE)
    static let navChat = Color(hex: 0x3DDBC4)
    static let navAccount = Color(hex: 0xFFB547)
    static let navSearch = Color(hex: 0xFF4D8D)
    static let radius: CGFloat = 18
}

struct GlassPanel: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(Theme.panel.opacity(0.85))
            .clipShape(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
                .stroke(Theme.hairline, lineWidth: 1))
    }
}
extension View { func glassPanel() -> some View { modifier(GlassPanel()) } }
