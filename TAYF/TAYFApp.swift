import SwiftUI

@main
struct TAYFApp: App {
    @StateObject private var lang = Lang()
    @StateObject private var session = Session()
    var body: some Scene {
        WindowGroup {
            Group {
                if session.signedIn || ProcessInfo.processInfo.environment["TAYF_PREVIEW_GATE"] == "1" { GateView() } else { LoginView() }
            }
            .environmentObject(lang)
            .environmentObject(session)
            .environment(\.layoutDirection, lang.isArabic ? .rightToLeft : .leftToRight)
            .preferredColorScheme(.dark)
        }
    }
}
