import SwiftUI

struct DashboardView: View {
    @EnvironmentObject var lang: Lang
    @Environment(\.dismiss) private var dismiss
    @State private var stats: [String: Any] = [:]
    @State private var loading = true
    @State private var denied = false

    private let fields = ["group_invites_pending", "outing_invites_pending", "support_threads", "support_waiting_reply"]
    private let keys = ["statGroupInvites", "statOutingInvites", "statSupportThreads", "statSupportWaiting"]

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Text(lang.t("ownerDashboard")).font(.system(size: 26, weight: .heavy)).foregroundColor(Theme.text)
                        Spacer()
                        Button { dismiss() } label: {
                            Image(systemName: "xmark").foregroundColor(Theme.muted)
                                .padding(10).background(Theme.panel).clipShape(Circle())
                        }
                    }
                    Text(lang.t("ownerDashboardSubtitle")).font(.system(size: 12)).foregroundColor(Theme.muted)

                    if loading { ProgressView().tint(.white).padding(.top, 30) }
                    else if denied {
                        Text(lang.t("ownerNotAvailable")).font(.system(size: 14)).foregroundColor(Theme.muted).padding(.top, 20)
                    } else {
                        VStack(spacing: 0) {
                            ForEach(Array(fields.enumerated()), id: \.offset) { i, f in
                                if i > 0 { Divider().background(Theme.hairline) }
                                HStack {
                                    Text(lang.t(keys[i])).font(.system(size: 15)).foregroundColor(Theme.text)
                                    Spacer()
                                    Text("\(stats[f] as? Int ?? 0)").font(.system(size: 17, weight: .semibold)).foregroundColor(Theme.accent)
                                }
                                .padding(.horizontal, 16).frame(height: 52)
                            }
                        }.glassPanel()

                        VStack(spacing: 0) {
                            ForEach(Array(["users", "groups", "outings_total", "outings_pending"].enumerated()), id: \.offset) { i, f in
                                if i > 0 { Divider().background(Theme.hairline) }
                                HStack {
                                    Text(f.replacingOccurrences(of: "_", with: " ")).font(.system(size: 15)).foregroundColor(Theme.text)
                                    Spacer()
                                    Text("\(stats[f] as? Int ?? 0)").font(.system(size: 17, weight: .semibold)).foregroundColor(Theme.accent)
                                }
                                .padding(.horizontal, 16).frame(height: 52)
                            }
                        }.glassPanel()
                    }
                }
                .padding(20)
            }
        }
        .environment(\.layoutDirection, lang.isArabic ? .rightToLeft : .leftToRight)
        .task { await load() }
    }

    private func load() async {
        if Preview.on {
            stats = ["group_invites_pending": 3, "outing_invites_pending": 1, "support_threads": 5, "support_waiting_reply": 2,
                     "users": 120, "groups": 14, "outings_total": 33, "outings_pending": 4]
            loading = false
            return
        }
        guard let d = try? await API.rpc("owner_admin_stats", [:]) else { loading = false; denied = true; return }
        if let r = try? JSONSerialization.jsonObject(with: d) as? [String: Any] {
            stats = r; loading = false
        } else { loading = false; denied = true }
    }
}
