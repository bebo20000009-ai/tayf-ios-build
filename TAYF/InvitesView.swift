import SwiftUI

struct InviteRow: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let isGroup: Bool
}

struct InvitesView: View {
    @EnvironmentObject var lang: Lang
    @EnvironmentObject var session: Session
    @Environment(\.dismiss) private var dismiss
    @State private var rows: [InviteRow] = []
    @State private var loading = true
    @State private var busy = ""

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text(lang.t("invites")).font(.system(size: 30, weight: .heavy)).foregroundColor(Theme.text)
                        Spacer()
                        Button { dismiss() } label: {
                            Image(systemName: "xmark").foregroundColor(Theme.muted)
                                .padding(10).background(Theme.panel).clipShape(Circle())
                        }
                    }
                    if loading { ProgressView().tint(.white).padding(.top, 30) }
                    else if rows.isEmpty {
                        Text(lang.t("noInvites")).font(.system(size: 14)).foregroundColor(Theme.muted).padding(.top, 20)
                    }
                    ForEach(rows) { r in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(r.isGroup ? lang.t("groupInviteTitle") : lang.t("outingInviteTitle"))
                                .font(.system(size: 11, weight: .medium)).foregroundColor(Theme.muted)
                            Text(r.title).font(.system(size: 16, weight: .semibold)).foregroundColor(Theme.text)
                            if !r.subtitle.isEmpty {
                                Text(r.subtitle).font(.system(size: 12)).foregroundColor(Theme.muted)
                            }
                            HStack(spacing: 10) {
                                Button { Task { await answer(r, true) } } label: {
                                    Text(lang.t("accept")).font(.system(size: 14, weight: .semibold))
                                        .foregroundColor(.black).frame(maxWidth: .infinity).frame(height: 40)
                                        .background(Theme.accent).clipShape(Capsule())
                                }
                                Button { Task { await answer(r, false) } } label: {
                                    Text(lang.t("decline")).font(.system(size: 14, weight: .medium))
                                        .foregroundColor(Theme.text).frame(maxWidth: .infinity).frame(height: 40)
                                        .background(Theme.panel).clipShape(Capsule())
                                }
                            }
                            .disabled(busy == r.id)
                            .opacity(busy == r.id ? 0.5 : 1)
                        }
                        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassPanel()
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
            rows = [InviteRow(id: "g1", title: "Sample group invite (CI fixture)", subtitle: "", isGroup: true),
                    InviteRow(id: "o1", title: "Sample outing invite (CI fixture)", subtitle: "Cairo", isGroup: false)]
            loading = false
            return
        }
        guard let me = API.userId() else { loading = false; return }
        do {
            var out: [InviteRow] = []
            if let g = try? await API.get("social_invitations?select=id,group_id&recipient_id=eq.\(me)&status=eq.pending&order=created_at.desc&limit=100") {
                let gids = g.compactMap { $0["group_id"] as? String }
                var names: [String: String] = [:]
                if !gids.isEmpty,
                   let groups = try? await API.get("social_groups?select=id,name&id=in.(\(gids.joined(separator: ",")))") {
                    for gr in groups {
                        if let gid = gr["id"] as? String { names[gid] = gr["name"] as? String }
                    }
                }
                out += g.compactMap { r in
                    guard let id = r["id"] as? String, let gid = r["group_id"] as? String else { return nil }
                    return InviteRow(id: "g:" + id, title: names[gid] ?? gid, subtitle: "", isGroup: true)
                }
            }
            if let o = try? await API.get("outing_invitations?select=id,outing_id,user_id,initiator,status&status=eq.pending&order=created_at.desc&limit=100") {
                let mine = o.filter { ($0["user_id"] as? String) == me }
                let ids = mine.compactMap { $0["outing_id"] as? String }
                var titles: [String: String] = [:]
                if !ids.isEmpty,
                   let props = try? await API.get("outing_proposals?select=id,title,city&id=in.(\(ids.joined(separator: ",")))") {
                    for p in props {
                        if let pid = p["id"] as? String {
                            titles[pid] = (p["title"] as? String ?? "") + ((p["city"] as? String).map { " · " + $0 } ?? "")
                        }
                    }
                }
                out += mine.compactMap { r in
                    guard let id = r["id"] as? String, let oid = r["outing_id"] as? String else { return nil }
                    return InviteRow(id: "o:" + id, title: titles[oid] ?? oid, subtitle: "", isGroup: false)
                }
            }
            rows = out
            loading = false
        } catch APIError.unauthorized {
            session.signOut()
        } catch { loading = false }
    }

    private func answer(_ r: InviteRow, _ accept: Bool) async {
        busy = r.id
        let isGroup = r.id.hasPrefix("g:")
        let raw = String(r.id.dropFirst(2))
        if Preview.on {
            rows.removeAll { $0.id == r.id }
            busy = ""
            return
        }
        do {
            if isGroup {
                try await API.rpc("social_answer_invite", ["invitation": raw, "accept": accept])
            } else {
                try await API.rpc("outing_answer", ["invitation": raw, "accept": accept])
            }
            rows.removeAll { $0.id == r.id }
        } catch APIError.unauthorized {
            session.signOut()
        } catch { }
        busy = ""
    }
}
