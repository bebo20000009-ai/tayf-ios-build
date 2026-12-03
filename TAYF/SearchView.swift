import SwiftUI

struct UserHit: Identifiable { let id: String; let username: String; let displayName: String }

struct SearchView: View {
    @EnvironmentObject var lang: Lang
    @EnvironmentObject var session: Session
    @State private var query = Preview.on ? "sam" : ""
    @State private var hits: [UserHit] = []
    @State private var searched = false
    @State private var failed = false

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                ScreenTitle(text: lang.t("searchTab"))
                HStack {
                    Image(systemName: "magnifyingglass").foregroundColor(Theme.muted)
                    TextField(lang.t("searchByUsername"), text: $query)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                        .foregroundColor(Theme.text)
                }.padding(14).glassPanel()
                if failed { Text(lang.t("usernameSearchError")).foregroundColor(.red).font(.system(size: 14)) }
                else if searched && hits.isEmpty { Text(lang.t("noResults")).foregroundColor(Theme.muted).padding(.top, 20) }
                ForEach(hits) { h in
                    HStack(spacing: 12) {
                        Avatar(name: h.username)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("@" + h.username).font(.system(size: 16, weight: .semibold)).foregroundColor(Theme.text)
                            if !h.displayName.isEmpty { Text(h.displayName).font(.system(size: 13)).foregroundColor(Theme.muted) }
                        }
                        Spacer()
                    }.padding(12).frame(maxWidth: .infinity).glassPanel()
                }
            }
            .padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 110)
        }
        .task(id: query) { await search() }
    }

    private func search() async {
        let q = query.trimmingCharacters(in: .whitespaces)
        failed = false
        guard q.count >= 2 else { hits = []; searched = false; return }
        if Preview.on {
            // CI screenshot fixture only.
            hits = [UserHit(id: "1", username: "sample_one", displayName: "Sample One (CI fixture)"),
                    UserHit(id: "2", username: "sample_two", displayName: "Sample Two (CI fixture)")]
            searched = true; return
        }
        try? await Task.sleep(nanoseconds: 350_000_000)   // debounce; cancelled when the query changes
        if Task.isCancelled { return }
        do {
            let d = try await API.rpc("social_search_usernames", ["p_query": q])
            let arr = (try? JSONSerialization.jsonObject(with: d) as? [[String: Any]]) ?? []
            hits = arr.compactMap { r in
                guard let id = r["id"] as? String, let u = r["username"] as? String else { return nil }
                return UserHit(id: id, username: u, displayName: r["display_name"] as? String ?? "")
            }
            searched = true
        } catch APIError.unauthorized {
            session.signOut()
        } catch { if !Task.isCancelled { failed = true } }
    }
}
