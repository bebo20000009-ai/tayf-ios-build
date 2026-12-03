import SwiftUI
import CoreLocation

struct Msg: Identifiable {
    let id: String
    let senderId: String
    let body: String
    let kind: String
    let at: Date?
    let replyTo: String?
}

struct ChatView: View {
    @EnvironmentObject var lang: Lang
    @EnvironmentObject var session: Session
    @Environment(\.dismiss) private var dismiss
    let groupId: String
    let title: String
    let isGroup: Bool

    @State private var msgs: [Msg] = []
    @State private var text = ""
    @State private var sending = false
    @State private var failed = false
    @State private var loading = true
    @State private var replyTarget: Msg?
    @State private var showInfo = ProcessInfo.processInfo.environment["TAYF_PREVIEW_GROUPINFO"] == "1"
    @State private var locating = false
    @State private var locErr: String?

    private var me: String { API.userId() ?? "me" }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            VStack(spacing: 0) {
                header
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 8) {
                            if loading {
                                ProgressView().tint(.white).padding(.top, 30)
                            } else if msgs.isEmpty {
                                Text(lang.t("emptyConversation")).foregroundColor(Theme.muted).padding(.top, 40)
                            }
                            ForEach(msgs) { m in
                                bubble(m).id(m.id)
                            }
                        }
                        .padding(.horizontal, 14).padding(.vertical, 12)
                    }
                    .onChange(of: msgs.count) { _ in
                        if let l = msgs.last { withAnimation { proxy.scrollTo(l.id, anchor: .bottom) } }
                    }
                }
                composer
            }
        }
        .environment(\.layoutDirection, lang.isArabic ? .rightToLeft : .leftToRight)
        .sheet(isPresented: $showInfo) {
            GroupInfoView(groupId: groupId, title: title, isGroup: isGroup, onLeft: { dismiss() })
                .environmentObject(lang)
        }
        .task { await load() }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Button { dismiss() } label: {
                Image(systemName: "chevron.backward").foregroundColor(Theme.text).font(.system(size: 18, weight: .semibold))
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 17, weight: .semibold)).foregroundColor(Theme.text).lineLimit(1)
                if !isGroup {
                    Text(lang.t("directConversation")).font(.system(size: 12)).foregroundColor(Theme.muted)
                }
            }
            Spacer()
            if isGroup {
                Button { showInfo = true } label: {
                    Image(systemName: "person.2").foregroundColor(Theme.muted)
                }
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .background(Theme.background)
        .overlay(Rectangle().fill(Theme.hairline).frame(height: 1), alignment: .bottom)
    }

    private func bubble(_ m: Msg) -> some View {
        let mine = m.senderId == me
        return HStack {
            if mine { Spacer(minLength: 40) }
            VStack(alignment: .leading, spacing: 4) {
                if let rid = m.replyTo {
                    HStack(spacing: 6) {
                        Rectangle().fill(Theme.accent).frame(width: 2)
                        Text(originalBody(rid)).font(.system(size: 12)).foregroundColor(Theme.muted).lineLimit(1)
                    }
                    .padding(.vertical, 2)
                }
                content(m)
                HStack(spacing: 6) {
                    if let d = m.at { Text(ChatsView.short(d, lang.isArabic)).font(.system(size: 11)).foregroundColor(Theme.muted) }
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 9)
            .background(mine ? Theme.myBubble : Theme.panel)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .onLongPressGesture { replyTarget = m }
            if !mine { Spacer(minLength: 40) }
        }
    }

    @ViewBuilder
    private func content(_ m: Msg) -> some View {
        switch m.kind {
        case "location":
            HStack(spacing: 6) {
                Image(systemName: "mappin.and.ellipse").foregroundColor(Theme.accent)
                Text(lang.t("locationMsg")).foregroundColor(Theme.text)
            }
        case "image":
            HStack(spacing: 6) {
                Image(systemName: "photo").foregroundColor(Theme.accent)
                Text(lang.t("attachPhoto")).foregroundColor(Theme.text)
            }
        case "voice":
            HStack(spacing: 6) {
                Image(systemName: "waveform").foregroundColor(Theme.accent)
                Text(lang.t("attachVoice")).foregroundColor(Theme.text)
            }
        case "file":
            HStack(spacing: 6) {
                Image(systemName: "doc").foregroundColor(Theme.accent)
                Text(lang.t("attachFile")).foregroundColor(Theme.text)
            }
        case "contact":
            HStack(spacing: 6) {
                Image(systemName: "person.crop.circle").foregroundColor(Theme.accent)
                Text(lang.t("attachContact")).foregroundColor(Theme.text)
            }
        default:
            Text(m.body).font(.system(size: 15)).foregroundColor(Theme.text)
        }
    }

    private var composer: some View {
        VStack(spacing: 0) {
            if let r = replyTarget {
                HStack(spacing: 8) {
                    Rectangle().fill(Theme.accent).frame(width: 2, height: 26)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(lang.t("replyingTo")).font(.system(size: 11)).foregroundColor(Theme.muted)
                        Text(originalBody(r.id)).font(.system(size: 12)).foregroundColor(Theme.text).lineLimit(1)
                    }
                    Spacer()
                    Button { replyTarget = nil } label: {
                        Image(systemName: "xmark").font(.system(size: 12)).foregroundColor(Theme.muted)
                    }
                }
                .padding(.horizontal, 14).padding(.vertical, 6)
            }
            if failed {
                Text(lang.t("sendFailed")).font(.system(size: 12)).foregroundColor(Color(hex: 0xFF6B6B))
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(.top, 4)
            }
            if let e = locErr {
                Text(e).font(.system(size: 12)).foregroundColor(Color(hex: 0xFF6B6B))
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(.top, 4)
            }
            HStack(spacing: 10) {
                TextField("", text: $text, axis: .vertical)
                    .lineLimit(1...4)
                    .foregroundColor(Theme.text)
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .background(Theme.panel)
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                Button { Task { await sendLocation() } } label: {
                    if locating { ProgressView().tint(Theme.muted).frame(width: 34, height: 40) }
                    else { Image(systemName: "mappin.and.ellipse").font(.system(size: 17)).foregroundColor(Theme.muted).frame(width: 34, height: 40) }
                }
                .disabled(locating)
                Button { Task { await send() } } label: {
                    Image(systemName: "paperplane.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.black)
                        .frame(width: 40, height: 40)
                        .background(Theme.accent).clipShape(Circle())
                }
                .disabled(sending || text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .opacity(sending || text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.5 : 1)
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
        }
        .background(Theme.background)
        .overlay(Rectangle().fill(Theme.hairline).frame(height: 1), alignment: .top)
    }

    private func originalBody(_ id: String) -> String {
        guard let m = msgs.first(where: { $0.id == id }) else { return lang.t("replyUnavailable") }
        switch m.kind {
        case "location": return lang.t("locationMsg")
        case "image": return lang.t("attachPhoto")
        case "voice": return lang.t("attachVoice")
        case "file": return lang.t("attachFile")
        case "contact": return lang.t("attachContact")
        default: return m.body
        }
    }

    private func load() async {
        if Preview.on {
            // CI screenshot fixture only.
            let t = Date()
            msgs = [
                Msg(id: "1", senderId: "other", body: "See you there at 8", kind: "text", at: t.addingTimeInterval(-3600), replyTo: nil),
                Msg(id: "2", senderId: me, body: "", kind: "location", at: t.addingTimeInterval(-1800), replyTo: "1"),
                Msg(id: "3", senderId: me, body: "Confirmed, I am in", kind: "text", at: t, replyTo: nil)
            ]
            loading = false
            return
        }
        loading = true; failed = false
        do {
            let rows = try await API.get("social_messages?select=id,group_id,sender_id,body,created_at,reply_to,kind&group_id=eq.\(groupId)&order=created_at.desc&order=id.desc&limit=50")
            msgs = rows.compactMap { r -> Msg? in
                guard let id = r["id"] as? String else { return nil }
                return Msg(id: id, senderId: r["sender_id"] as? String ?? "", body: r["body"] as? String ?? "",
                           kind: r["kind"] as? String ?? "text", at: parseDate(r["created_at"] as? String),
                           replyTo: r["reply_to"] as? String)
            }.reversed()
            loading = false
        } catch APIError.unauthorized {
            session.signOut()
        } catch { loading = false; failed = true }
    }

    private func sendLocation() async {
        locErr = nil
        let status = CLLocationManager().authorizationStatus
        if status == .denied || status == .restricted { locErr = lang.t("locationPermission"); return }
        locating = true
        let loc = await OneShotLocation().request()
        locating = false
        guard let loc = loc else { locErr = lang.t("locationUnavailable"); return }
        if Preview.on {
            msgs.append(Msg(id: UUID().uuidString, senderId: me, body: "", kind: "location", at: Date(), replyTo: replyTarget?.id))
            replyTarget = nil
            return
        }
        var args: [String: Any] = ["g": groupId, "message_id": UUID().uuidString, "p_kind": "location",
                                   "payload": ["lat": loc.coordinate.latitude, "lng": loc.coordinate.longitude]]
        if let r = replyTarget { args["p_reply_to"] = r.id }
        do {
            try await API.rpc("social_send_structured", args)
            replyTarget = nil
            await load()
        } catch APIError.unauthorized {
            session.signOut()
        } catch { locErr = lang.t("locationUnavailable") }
    }

    private func send() async {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        sending = true; failed = false
        if Preview.on {
            msgs.append(Msg(id: UUID().uuidString, senderId: me, body: t, kind: "text", at: Date(), replyTo: replyTarget?.id))
            text = ""; replyTarget = nil; sending = false
            return
        }
        var args: [String: Any] = ["g": groupId, "message_id": UUID().uuidString, "message_body": t]
        if let r = replyTarget { args["p_reply_to"] = r.id }
        do {
            try await API.rpc("social_send_message", args)
            text = ""; replyTarget = nil
            await load()
        } catch APIError.unauthorized {
            session.signOut()
        } catch { failed = true }
        sending = false
    }
}
