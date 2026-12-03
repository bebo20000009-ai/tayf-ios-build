import SwiftUI

@main
struct TAYFApp: App {
    @StateObject private var lang = Lang()
    @StateObject private var session = Session()
    @State private var update: AppUpdate? = ProcessInfo.processInfo.environment["TAYF_PREVIEW_UPDATE"] == "1" ? UpdateCheck.preview : nil
    @Environment(\.scenePhase) private var phase

    // CI screenshot flags only.
    private var previewGate: Bool { ProcessInfo.processInfo.environment["TAYF_PREVIEW_GATE"] == "1" }
    private var previewUpdate: Bool { ProcessInfo.processInfo.environment["TAYF_PREVIEW_UPDATE"] == "1" }

    var body: some Scene {
        WindowGroup {
            Group {
                if session.signedIn || previewGate { GateView() } else { LoginView() }
            }
            .environmentObject(lang)
            .environmentObject(session)
            .environment(\.layoutDirection, lang.isArabic ? .rightToLeft : .leftToRight)
            .preferredColorScheme(.dark)
            .sheet(item: $update) { u in
                UpdateSheet(update: u).environmentObject(lang)
            }
            .task { await checkUpdate() }
            .onChange(of: phase) { p in
                if p == .active { Task { await checkUpdate() } }
            }
        }
    }

    private func checkUpdate() async {
        if previewUpdate { return }
        guard UpdateCheck.enabled else { return }
        if let u = await UpdateCheck.fetch() { update = u }
    }
}
