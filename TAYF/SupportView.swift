import SwiftUI

struct SupportMsg: Identifiable {
    let id: String
    let sender: String
    let body: String
    let at: Date?
}

struct SupportView: View {
    @EnvironmentObject var lang: Lang
    @EnvironmentObject var session: Session
    @Environment(\.dismiss) private var dismiss
    @State private var threadId: String?
    @State private var msgs: [SupportMsg] = []
    @State private var text = ""
    @State private var loading = true
    @State private var failed = false
    @State private var sending = false

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            VStack(spacing: 0) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(lang.t("supportTitle")).font(.system(size: 22, weight: .heavy)).foregroundColor(Theme.text)
                        Text(lang.t("supportSubtitle")).font(.system(size: 11)).foregroundColor(Theme.muted).lineLimit(2)
                    }
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").foregroundColor(Theme.muted)
                            .padding(10).background(Theme.panel).clipShape(Circle())
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, 12)

                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 8) {
                            if loading { ProgressView().tint(.white).padding(.top, 30) }
                            else if failed {
                                Text(lang.t("supportLoadError")).font(.system(size: 13)).foregroundColor(Color(hex: 0xFF6B6B))
                            } else if msgs.isEmpty {
                                Text(lang.t("supportEmptyHint")).font(.system(size: 13)).foregroundColor(Theme.muted).padding(.top, 30)
                            }
                            ForEach(msgs) { m in
                                let mine = m.sender == "user"
                                HStack {
                                    if mine { Spacer(minLength: 40) }
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(m.body).font(.system(size: 15)).foregroundColor(Theme.text)
                                        if let d = m.at {
                                            Text(ChatsView.short(d, lang.isArabic)).font(.system(size: 11)).foregroundColor(Theme.muted)
                                        }
                                    }
                                    .padding(.horizontal, 12).padding(.vertical, 9)
                                    .background(mine ? Theme.myBubble : Theme.panel)
                                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                                    if !mine { Spacer(minLength: 40) }
                                }
                                .id(m.id)
                            }
                        }
                        .padding(.horizontal, 14).padding(.vertical, 12)
                    }
                    .onChange(of: msgs.count) { _ in
                        if let l = msgs.last { withAnimation { proxy.scrollTo(l.id, anchor: .bottom) } }
                    }
                }

                HStack(spacing: 10) {
                    TextField(lang.t("supportPlaceholder"), text: $text, axis: .vertical)
                        .lineLimit(1...4)
                        .foregroundColor(Theme.text)
                        .padding(.horizontal, 14).padding(.vertical, 10)
                        .background(Theme.panel)
                        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                    Button { Task { await send() } } label: {
                        Image(systemName: "paperplane.fill").font(.system(size: 16, weight: .semibold))
                            .foregroundColor(.black).frame(width: 40, height: 40)
                            .background(Theme.accent).clipShape(Circle())
                    }
                    .disabled(sending || text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .padding(.horizontal, 14).padding(.vertical, 10)
                .overlay(Rectangle().fill(Theme.hairline).frame(height: 1), alignment: .top)
            }
        }
        .environment(\.layoutDirection, lang.isArabic ? .rightToLeft : .leftToRight)
        .task { await load() }
    }

    private func load() async {
        if Preview.on {
            msgs = [SupportMsg(id: "1", sender: "user", body: "How do I leave an outing? (CI fixture)", at: Date().addingTimeInterval(-3600)),
                    SupportMsg(id: "2", sender: "support", body: "Open the outing and tap leave. (CI fixture)", at: Date().addingTimeInterval(-3000))]
            loading = false
            return
        }
        guard let me = API.userId() else { failed = true; loading = false; return }
        do {
            var tid: String?
            let threads = try await API.get("support_threads?select=id,user_id,created_at&user_id=eq.\(me)&limit=1")
            tid = threads.first?["id"] as? String
            if tid == nil {
                let d = try await API.post("support_threads", ["user_id": me])
                let rows = (try? JSONSerialization.jsonObject(with: d) as? [[String: Any]]) ?? []
                tid = rows.first?["id"] as? String
            }
            guard let t = tid else { failed = true; loading = false; return }
            threadId = t
            let rows = try await API.get("support_messages?select=id,thread_id,sender,body,created_at&thread_id=eq.\(t)&order=created_at.asc&limit=200")
            msgs = rows.compactMap { r in
                guard let id = r["id"] as? String else { return nil }
                return SupportMsg(id: id, sender: r["sender"] as? String ?? "", body: r["body"] as? String ?? "",
                                  at: parseDate(r["created_at"] as? String))
            }
            loading = false
        } catch APIError.unauthorized {
            session.signOut()
        } catch { loading = false; failed = true }
    }

    private func send() async {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        sending = true
        if Preview.on {
            msgs.append(SupportMsg(id: UUID().uuidString, sender: "user", body: t, at: Date()))
            text = ""; sending = false
            return
        }
        guard let tid = threadId else { sending = false; failed = true; return }
        do {
            try await API.post("support_messages", ["thread_id": tid, "sender": "user", "body": t])
            text = ""
            await load()
        } catch APIError.unauthorized {
            session.signOut()
        } catch { failed = true }
        sending = false
    }
}
