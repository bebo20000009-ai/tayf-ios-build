import SwiftUI

struct ChatRow: Identifiable {
    let id: String
    let title: String
    let kind: String          // "dm" or "group"
    let lastBody: String
    let lastAt: Date?
}

struct ChatsView: View {
    @EnvironmentObject var lang: Lang
    @EnvironmentObject var session: Session
    @State private var rows: [ChatRow] = []
    @State private var filter = 0          // 0 all, 1 outings/groups, 2 people
    @State private var loading = true
    @State private var failed = false
    @State private var open: ChatRow? = ProcessInfo.processInfo.environment["TAYF_PREVIEW_CHAT"] == "1"
        ? ChatRow(id: "1", title: "Sample group (CI fixture)", kind: "group", lastBody: "See you there", lastAt: nil) : nil

    private var shown: [ChatRow] {
        switch filter {
        case 1: return rows.filter { $0.kind != "dm" }
        case 2: return rows.filter { $0.kind == "dm" }
        default: return rows
        }
    }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 10) {
                ScreenTitle(text: lang.t("chatsTab"))
                HStack(spacing: 8) {
                    FilterChip(text: lang.t("chipAll"), on: filter == 0) { filter = 0 }
                    FilterChip(text: lang.t("chipOutings"), on: filter == 1) { filter = 1 }
                    FilterChip(text: lang.t("chipPeople"), on: filter == 2) { filter = 2 }
                    Spacer()
                }
                if loading { ProgressView().tint(.white).padding(.top, 40) }
                else if failed {
                    VStack(spacing: 12) {
                        Text(lang.t("noConnection")).foregroundColor(Theme.text)
                        Button(lang.t("retry")) { Task { await load() } }.foregroundColor(Theme.accent)
                    }.padding(.top, 40)
                } else {
                    ForEach(shown) { r in
                        Button { open = r } label: {
                        HStack(spacing: 12) {
                            Avatar(name: r.title)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(r.title).font(.system(size: 16, weight: .semibold)).foregroundColor(Theme.text).lineLimit(1)
                                Text(r.lastBody).font(.system(size: 14)).foregroundColor(Theme.muted).lineLimit(1)
                            }
                            Spacer()
                            if let d = r.lastAt {
                                Text(Self.short(d, lang.isArabic)).font(.system(size: 12)).foregroundColor(Theme.muted)
                            }
                        }
                        .padding(12).frame(maxWidth: .infinity).glassPanel()
                        }
                    }
                }
            }
            .padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 110)
        }
        .refreshable { await load() }
        .onReceive(NotificationCenter.default.publisher(for: .tayfGroupsChanged)) { _ in Task { await load() } }
        .task { await load() }
        .fullScreenCover(item: $open) { r in
            ChatView(groupId: r.id, title: r.title, isGroup: r.kind != "dm")
        }
    }

    static func short(_ d: Date, _ ar: Bool) -> String {
        let f = DateFormatter(); f.dateStyle = .none; f.timeStyle = .short
        f.locale = Locale(identifier: ar ? "ar_EG" : "en_US"); return f.string(from: d)
    }

    private func preview(_ body: String) -> String {
        // Location messages are JSON, voice/image rows carry no text.
        if body.hasPrefix("{") { return lang.t("locationMsg") }
        return body
    }

    private func load() async {
        if Preview.on {
            // CI screenshot fixture only.
            rows = [ChatRow(id: "1", title: "Sample group (CI fixture)", kind: "group", lastBody: "See you there", lastAt: Date()),
                    ChatRow(id: "2", title: "sample_one", kind: "dm", lastBody: "Hello", lastAt: Date().addingTimeInterval(-3600))]
            loading = false; return
        }
        guard let me = API.userId() else { failed = true; loading = false; return }
        loading = true; failed = false
        do {
            let d = try await API.rpc("social_my_groups", ["p_limit": 50])
            let groups = (try? JSONSerialization.jsonObject(with: d) as? [[String: Any]]) ?? []
            let gids = groups.compactMap { $0["id"] as? String }
            var last: [String: (String, Date?)] = [:]
            if !gids.isEmpty {
                let md = try await API.rpc("social_latest_messages", ["gids": gids])
                for m in (try? JSONSerialization.jsonObject(with: md) as? [[String: Any]]) ?? [] {
                    if let g = m["group_id"] as? String { last[g] = (m["body"] as? String ?? "", parseDate(m["created_at"] as? String)) }
                }
            }
            var out: [ChatRow] = []
            for g in groups {
                guard let id = g["id"] as? String else { continue }
                let kind = g["kind"] as? String ?? "group"
                var title = g["name"] as? String ?? ""
                if kind == "dm" {
                    // DM title is the other member's username.
                    if let pd = try? await API.rpc("group_member_profiles", ["p_group": id]),
                       let ps = try? JSONSerialization.jsonObject(with: pd) as? [[String: Any]],
                       let other = ps.first(where: { ($0["id"] as? String ?? $0["user_id"] as? String) != me }) {
                        title = other["username"] as? String ?? other["display_name"] as? String ?? title
                    }
                }
                let l = last[id]
                out.append(ChatRow(id: id, title: title, kind: kind, lastBody: preview(l?.0 ?? ""),
                                   lastAt: l?.1 ?? parseDate(g["created_at"] as? String)))
            }
            rows = out.sorted { ($0.lastAt ?? .distantPast) > ($1.lastAt ?? .distantPast) }
            loading = false
        } catch APIError.unauthorized {
            session.signOut()
        } catch { loading = false; failed = true }
    }
}

struct FilterChip: View {
    let text: String
    let on: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(text).font(.system(size: 14, weight: .medium))
                .foregroundColor(on ? .black : Theme.text)
                .padding(.horizontal, 14).padding(.vertical, 7)
                .background(on ? Theme.navChat : Theme.panel)
                .clipShape(Capsule())
                .overlay(Capsule().stroke(Theme.hairline, lineWidth: on ? 0 : 1))
        }
    }
}
