import SwiftUI

enum Preview {
    static var on: Bool { ProcessInfo.processInfo.environment["TAYF_PREVIEW_HOME"] == "1" }
}

struct ScreenTitle: View {
    let text: String
    var body: some View {
        Text(text).font(.system(size: 34, weight: .heavy)).foregroundColor(Theme.text)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct Avatar: View {
    let name: String
    var size: CGFloat = 46
    var body: some View {
        Circle().fill(Theme.myBubble.opacity(0.6)).frame(width: size, height: size)
            .overlay(Circle().stroke(Theme.hairline, lineWidth: 1))
            .overlay(Text(String(name.prefix(1)).uppercased())
                .font(.system(size: size * 0.4, weight: .bold)).foregroundColor(Theme.text))
    }
}

func statusLabel(_ s: String, _ lang: Lang) -> String {
    switch s {
    case "approved": return lang.t("approved")
    case "pending": return lang.t("pending")
    case "rejected": return lang.t("statusRejected")
    case "cancelled": return lang.t("statusCancelled")
    default: return s
    }
}

let isoFrac: ISO8601DateFormatter = { let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; return f }()
let isoPlain = ISO8601DateFormatter()
func parseDate(_ s: String?) -> Date? { s.flatMap { isoFrac.date(from: $0) ?? isoPlain.date(from: $0) } }
