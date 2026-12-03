import SwiftUI
import UIKit

struct GroupMember: Identifiable {
    let id: String
    let displayName: String
    let username: String
}

struct GroupInfoView: View {
    @EnvironmentObject var lang: Lang
    @Environment(\.dismiss) private var dismiss
    let groupId: String
    let title: String

    @State private var members: [GroupMember] = []
    @State private var loading = true
    @State private var link: String?
    @State private var creating = false
    @State private var linkFailed = false
    @State private var copied = false

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Text(title).font(.system(size: 24, weight: .heavy)).foregroundColor(Theme.text).lineLimit(2)
                        Spacer()
                        Button { dismiss() } label: {
                            Image(systemName: "xmark").foregroundColor(Theme.muted)
                                .padding(10).background(Theme.panel).clipShape(Circle())
                        }
                    }

                    Text("\(members.count)").font(.system(size: 13, weight: .medium)).foregroundColor(Theme.muted)
                    VStack(spacing: 0) {
                        if loading { ProgressView().tint(.white).padding(.vertical, 20) }
                        ForEach(Array(members.enumerated()), id: \.element.id) { i, m in
                            if i > 0 { Divider().background(Theme.hairline) }
                            HStack(spacing: 12) {
                                Avatar(name: m.displayName.isEmpty ? m.username : m.displayName, size: 40)
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(m.displayName.isEmpty ? m.username : m.displayName)
                                            .font(.system(size: 15, weight: .semibold)).foregroundColor(Theme.text)
                                        if m.id == API.userId() {
                                            Text(lang.t("you")).font(.system(size: 11)).foregroundColor(Theme.accent)
                                        }
                                    }
                                    if !m.username.isEmpty {
                                        Text("@" + m.username).font(.system(size: 12)).foregroundColor(Theme.muted)
                                    }
                                }
                                Spacer()
                            }
                            .padding(.horizontal, 14).frame(height: 60)
                        }
                    }.glassPanel()

                    VStack(alignment: .leading, spacing: 10) {
                        Text(lang.t("inviteToGroup")).font(.system(size: 15, weight: .semibold)).foregroundColor(Theme.text)
                        Text(lang.t("qrExplainer")).font(.system(size: 12)).foregroundColor(Theme.muted)
                        if let l = link {
                            Text(lang.t("inviteLinkLabel")).font(.system(size: 12)).foregroundColor(Theme.muted)
                            Text(l).font(.system(size: 13, design: .monospaced)).foregroundColor(Theme.text)
                                .textSelection(.enabled)
                            HStack(spacing: 10) {
                                Button {
                                    UIPasteboard.general.string = l
                                    copied = true
                                } label: {
                                    Text(lang.t("copyMessage")).font(.system(size: 14, weight: .medium))
                                        .foregroundColor(copied ? Theme.navChat : Theme.accent)
                                        .frame(maxWidth: .infinity).frame(height: 42)
                                        .background(Theme.panel).clipShape(Capsule())
                                }
                                if let u = URL(string: l) {
                                    ShareLink(item: u) {
                                        Text(lang.t("shareInvite")).font(.system(size: 14, weight: .medium))
                                            .foregroundColor(.black).frame(maxWidth: .infinity).frame(height: 42)
                                            .background(Theme.accent).clipShape(Capsule())
                                    }
                                }
                            }
                        } else if linkFailed {
                            Text(lang.t("linkBrokenBody")).font(.system(size: 12)).foregroundColor(Color(hex: 0xFF6B6B))
                        }
                        if link == nil {
                            Button { Task { await createLink() } } label: {
                                Text(creating ? lang.t("loadingInvite") : lang.t("inviteToGroup"))
                                    .font(.system(size: 15, weight: .semibold)).foregroundColor(.black)
                                    .frame(maxWidth: .infinity).frame(height: 46)
                                    .background(Theme.accent).clipShape(Capsule())
                            }
                            .disabled(creating)
                        }
                    }
                    .padding(14).glassPanel()
                }
                .padding(20)
            }
        }
        .environment(\.layoutDirection, lang.isArabic ? .rightToLeft : .leftToRight)
        .task { await load() }
    }

    private func load() async {
        if Preview.on {
            members = [GroupMember(id: API.userId() ?? "me", displayName: "Bebo Preview", username: "preview_user"),
                       GroupMember(id: "2", displayName: "Sample One", username: "sample_one"),
                       GroupMember(id: "3", displayName: "Sample Two", username: "sample_two")]
            loading = false
            return
        }
        let d = try? await API.rpc("group_member_profiles", ["p_group": groupId])
        let rows = (try? JSONSerialization.jsonObject(with: d ?? Data()) as? [[String: Any]]) ?? []
        members = rows.compactMap { r in
            let uid = (r["user_id"] as? String) ?? (r["id"] as? String) ?? ""
            guard !uid.isEmpty else { return nil }
            return GroupMember(id: uid, displayName: r["display_name"] as? String ?? "", username: r["username"] as? String ?? "")
        }
        loading = false
    }

    private func createLink() async {
        creating = true; linkFailed = false
        if Preview.on {
            link = "https://gettayf.pages.dev/#join/PREVIEWTOKEN"
            creating = false
            return
        }
        do {
            let d = try await API.rpc("social_create_link_invite", ["g": groupId])
            let obj = try? JSONSerialization.jsonObject(with: d)
            var token = ""
            if let s = obj as? String {
                token = s
            } else if let dict = obj as? [String: Any] {
                token = (dict["token"] as? String) ?? (dict["social_create_link_invite"] as? String) ?? ""
            } else if let raw = String(data: d, encoding: .utf8) {
                token = raw.trimmingCharacters(in: CharacterSet(charactersIn: "\"\n "))
            }
            if token.isEmpty { linkFailed = true } else { link = "https://gettayf.pages.dev/#join/" + token }
        } catch { linkFailed = true }
        creating = false
    }
}
