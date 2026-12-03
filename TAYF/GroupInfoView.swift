import SwiftUI
import UIKit

extension Notification.Name {
    static let tayfGroupsChanged = Notification.Name("tayf.groups.changed")
}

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
    var isGroup: Bool = true
    var onLeft: (() -> Void)? = nil

    @State private var members: [GroupMember] = []
    @State private var loading = true
    @State private var link: String?
    @State private var creating = false
    @State private var linkFailed = false
    @State private var copied = false
    @State private var askLeave = ProcessInfo.processInfo.environment["TAYF_PREVIEW_LEAVE"] == "1"
    @State private var leaving = false
    @State private var left = false
    @State private var leaveErr: String?
    @State private var isOwner = false

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Text(title).font(.cairo(24, "Cairo-ExtraBold")).foregroundColor(Theme.text).lineLimit(2)
                        Spacer()
                        Button { dismiss() } label: {
                            Image(systemName: "xmark").foregroundColor(Theme.muted)
                                .padding(10).background(Theme.panel).clipShape(Circle())
                        }
                    }

                    Text("\(members.count)").font(.cairo(13, "Cairo-Regular")).foregroundColor(Theme.muted)
                    VStack(spacing: 0) {
                        if loading { ProgressView().tint(.white).padding(.vertical, 20) }
                        ForEach(Array(members.enumerated()), id: \.element.id) { i, m in
                            if i > 0 { Divider().background(Theme.hairline) }
                            HStack(spacing: 12) {
                                Avatar(name: m.displayName.isEmpty ? m.username : m.displayName, size: 40)
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(m.displayName.isEmpty ? m.username : m.displayName)
                                            .font(.cairo(15, "Cairo-Bold")).foregroundColor(Theme.text)
                                        if m.id == API.userId() {
                                            Text(lang.t("you")).font(.cairo(11)).foregroundColor(Theme.accent)
                                        }
                                    }
                                    if !m.username.isEmpty {
                                        Text("@" + m.username).font(.cairo(12)).foregroundColor(Theme.muted)
                                    }
                                }
                                Spacer()
                            }
                            .padding(.horizontal, 14).frame(height: 60)
                        }
                    }.glassPanel()

                    VStack(alignment: .leading, spacing: 10) {
                        Text(lang.t("inviteToGroup")).font(.cairo(15, "Cairo-Bold")).foregroundColor(Theme.text)
                        Text(lang.t("qrExplainer")).font(.cairo(12)).foregroundColor(Theme.muted)
                        if let l = link {
                            HStack { Spacer(); QRView(text: l); Spacer() }
                            Text(lang.t("inviteLinkLabel")).font(.cairo(12)).foregroundColor(Theme.muted)
                            Text(l).font(.system(size: 13, design: .monospaced)).foregroundColor(Theme.text)
                                .textSelection(.enabled)
                            HStack(spacing: 10) {
                                Button {
                                    UIPasteboard.general.string = l
                                    copied = true
                                } label: {
                                    Text(lang.t("copyMessage")).font(.cairo(14, "Cairo-Regular"))
                                        .foregroundColor(copied ? Theme.navChat : Theme.accent)
                                        .frame(maxWidth: .infinity).frame(height: 42)
                                        .background(Theme.panel).clipShape(Capsule())
                                }
                                if let u = URL(string: l) {
                                    ShareLink(item: u) {
                                        Text(lang.t("shareInvite")).font(.cairo(14, "Cairo-Regular"))
                                            .foregroundColor(.black).frame(maxWidth: .infinity).frame(height: 42)
                                            .background(Theme.accent).clipShape(Capsule())
                                    }
                                }
                            }
                        } else if linkFailed {
                            Text(lang.t("linkBrokenBody")).font(.cairo(12)).foregroundColor(Color(hex: 0xFF6B6B))
                        }
                        if link == nil {
                            Button { Task { await createLink() } } label: {
                                Text(creating ? lang.t("loadingInvite") : lang.t("inviteToGroup"))
                                    .font(.cairo(15, "Cairo-Bold")).foregroundColor(.black)
                                    .frame(maxWidth: .infinity).frame(height: 46)
                                    .background(Theme.accent).clipShape(Capsule())
                            }
                            .disabled(creating)
                        }
                    }
                    .padding(14).glassPanel()

                    if isGroup && !isOwner {
                        VStack(alignment: .leading, spacing: 10) {
                            if left {
                                Text(lang.t("leftGroup")).font(.cairo(14, "Cairo-Regular")).foregroundColor(Theme.navChat)
                            }
                            if let e = leaveErr {
                                Text(e).font(.cairo(13)).foregroundColor(Color(hex: 0xFF6B6B))
                            }
                            Button { askLeave = true } label: {
                                Text(leaving ? lang.t("loadingDots") : lang.t("leaveGroup"))
                                    .font(.cairo(15, "Cairo-Bold"))
                                    .foregroundColor(Color(hex: 0xFF6B6B))
                                    .frame(maxWidth: .infinity).frame(height: 46)
                                    .background(Theme.panel).clipShape(Capsule())
                                    .overlay(Capsule().stroke(Theme.hairline, lineWidth: 1))
                            }
                            .disabled(leaving || left)
                            .opacity(leaving || left ? 0.6 : 1)
                        }
                        .padding(14).glassPanel()
                    }
                }
                .padding(20)
            }
        }
        .environment(\.layoutDirection, lang.isArabic ? .rightToLeft : .leftToRight)
        .confirmationDialog(lang.t("leaveGroup"), isPresented: $askLeave, titleVisibility: .visible) {
            Button(lang.t("leaveGroupConfirm"), role: .destructive) { Task { await leave() } }
            Button(lang.t("cancel"), role: .cancel) {}
        } message: {
            Text(lang.t("leaveGroupConfirmBody"))
        }
        .task { await load() }
    }

    private func load() async {
        if Preview.on {
            link = "https://gettayf.pages.dev/#join/PREVIEWTOKEN"
            members = [GroupMember(id: API.userId() ?? "me", displayName: "Bebo Preview", username: "preview_user"),
                       GroupMember(id: "2", displayName: "Sample One", username: "sample_one"),
                       GroupMember(id: "3", displayName: "Sample Two", username: "sample_two")]
            loading = false
            return
        }
        if let g = try? await API.get("social_groups?select=id,owner_id&id=eq.\(groupId)"),
           let row = g.first, let owner = row["owner_id"] as? String {
            isOwner = (owner == API.userId())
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

    private func leave() async {
        leaving = true; leaveErr = nil
        if Preview.on {
            left = true; leaving = false
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            dismiss()
            try? await Task.sleep(nanoseconds: 300_000_000)
            onLeft?()
            return
        }
        do {
            try await API.rpc("social_leave_group", ["g": groupId])
            left = true
            leaving = false
            NotificationCenter.default.post(name: .tayfGroupsChanged, object: nil)
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            dismiss()
            try? await Task.sleep(nanoseconds: 300_000_000)
            onLeft?()
        } catch {
            leaveErr = lang.t("leaveGroupFailed")
            leaving = false
        }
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
