import SwiftUI

struct MyOuting: Identifiable {
    let outing: Outing
    let status: String
    var id: String { outing.id }
}

struct MyOutingsView: View {
    @EnvironmentObject var lang: Lang
    @EnvironmentObject var session: Session
    @State private var items: [MyOuting] = []
    @State private var loading = true
    @State private var failed = false

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 14) {
                ScreenTitle(text: lang.t("myOutings"))
                if loading { ProgressView().tint(.white).padding(.top, 40) }
                else if failed {
                    VStack(spacing: 12) {
                        Text(lang.t("noConnection")).foregroundColor(Theme.text)
                        Button(lang.t("retry")) { Task { await load() } }.foregroundColor(Theme.accent)
                    }.padding(.top, 40)
                } else if items.isEmpty {
                    Text(lang.t("myOutingsEmpty")).foregroundColor(Theme.muted).multilineTextAlignment(.center).padding(.top, 40)
                } else {
                    ForEach(items) { item in
                        VStack(alignment: .leading, spacing: 6) {
                            Chip(text: statusLabel(item.status, lang))
                            OutingCard(o: item.outing)
                        }
                    }
                }
            }
            .padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 110)
        }
        .refreshable { await load() }
        .task { await load() }
    }

    private func load() async {
        if Preview.on {
            // CI screenshot fixture only.
            items = [MyOuting(outing: Outing(id: "1", title: "Sample outing (CI fixture)", section: "Food", city: "Cairo", budget: 150, capacity: 6,
                                          startsAt: Date().addingTimeInterval(86400 * 3), cover: nil), status: "approved")]
            loading = false; return
        }
        guard let me = API.userId() else { failed = true; loading = false; return }
        loading = true; failed = false
        do {
            // Participants first, so far-future outings are not dropped by a row limit.
            let parts = try await API.get("outing_participants?select=outing_id&user_id=eq.\(me)&limit=100")
            let ids = parts.compactMap { $0["outing_id"] as? String }
            var filter = "organizer_id.eq.\(me)"
            if !ids.isEmpty { filter += ",id.in.(\(ids.joined(separator: ",")))" }
            let rows = try await API.get("outing_proposals?select=id,organizer_id,title,section,budget_egp,starts_at,capacity,status,city,cover&or=(\(filter))&order=starts_at.asc&limit=100")
            items = rows.compactMap { (r: [String: Any]) -> MyOuting? in
                guard let id = r["id"] as? String else { return nil }
                let o = Outing(id: id, title: r["title"] as? String ?? "", section: r["section"] as? String ?? "",
                               city: r["city"] as? String ?? "", budget: r["budget_egp"] as? Int,
                               capacity: r["capacity"] as? Int, startsAt: parseDate(r["starts_at"] as? String),
                               cover: r["cover"] as? String)
                return MyOuting(outing: o, status: r["status"] as? String ?? "")
            }
            loading = false
        } catch APIError.unauthorized {
            session.signOut()
        } catch { loading = false; failed = true }
    }
}
