import SwiftUI

struct PollOption: Identifiable {
    let id: String
    let label: String
    let votes: Int
}

struct FeedPost: Identifiable {
    let id: String
    let kind: String
    let body: String
    let at: Date?
    let media: String?
    let question: String
    let options: [PollOption]
    let myVote: String?
    let likes: Int
    let liked: Bool
    let comments: Int

    static func parse(_ r: [String: Any]) -> FeedPost? {
        guard let id = r["id"] as? String else { return nil }
        let opts = (r["options"] as? [[String: Any]] ?? []).compactMap { o -> PollOption? in
            guard let oid = o["id"] as? String else { return nil }
            return PollOption(id: oid, label: o["label"] as? String ?? "", votes: o["votes"] as? Int ?? 0)
        }
        return FeedPost(id: id, kind: r["kind"] as? String ?? "text", body: r["body"] as? String ?? "",
                        at: parseDate(r["published_at"] as? String), media: r["media_url"] as? String,
                        question: r["poll_question"] as? String ?? "", options: opts,
                        myVote: r["my_vote"] as? String, likes: r["like_count"] as? Int ?? 0,
                        liked: r["liked_by_me"] as? Bool ?? false, comments: r["comment_count"] as? Int ?? 0)
    }
}

struct FeedView: View {
    @EnvironmentObject var lang: Lang
    @EnvironmentObject var session: Session
    @State private var posts: [FeedPost] = []
    @State private var loading = true
    @State private var failed = false
    @State private var more = true
    @State private var openComments: FeedPost?

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 14) {
                ScreenTitle(text: lang.t("forYou"))
                if loading { ProgressView().tint(.white).padding(.top, 40) }
                else if failed {
                    VStack(spacing: 12) {
                        Text(lang.t("noConnection")).foregroundColor(Theme.text)
                        Button(lang.t("retry")) { Task { await load() } }.foregroundColor(Theme.accent)
                    }.padding(.top, 40)
                } else if posts.isEmpty {
                    Text(lang.t("emptyConversation")).foregroundColor(Theme.muted).padding(.top, 40)
                }
                ForEach(posts) { p in
                    card(p)
                        .onAppear { if p.id == posts.last?.id { Task { await load(next: true) } } }
                }
            }
            .padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 110)
        }
        .refreshable { await load() }
        .task { await load() }
        .sheet(item: $openComments) { p in
            CommentsSheet(post: p)
                .environmentObject(lang)
                .environment(\.layoutDirection, lang.isArabic ? .rightToLeft : .leftToRight)
        }
    }

    private func card(_ p: FeedPost) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if !p.body.isEmpty {
                Text(p.body).font(.system(size: 15)).foregroundColor(Theme.text)
            }
            if p.kind == "poll" && !p.question.isEmpty && p.body.isEmpty {
                Text(p.question).font(.system(size: 15, weight: .semibold)).foregroundColor(Theme.text)
            }
            if let m = p.media, let u = URL(string: m), m.hasPrefix("http") {
                AsyncImage(url: u) { $0.resizable().scaledToFill() } placeholder: { Color.clear }
                    .frame(height: 180).frame(maxWidth: .infinity).clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            if p.kind == "poll" && !p.options.isEmpty {
                VStack(spacing: 6) {
                    ForEach(p.options) { o in pollRow(p, o) }
                }
            }
            HStack(spacing: 18) {
                Button { Task { await toggleLike(p) } } label: {
                    HStack(spacing: 5) {
                        Image(systemName: p.liked ? "heart.fill" : "heart").foregroundColor(p.liked ? Color(hex: 0xFF4D8D) : Theme.muted)
                        Text("\(p.likes)").font(.system(size: 13)).foregroundColor(Theme.muted)
                    }
                }
                Button { openComments = p } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "bubble.right").foregroundColor(Theme.muted)
                        Text("\(p.comments)").font(.system(size: 13)).foregroundColor(Theme.muted)
                    }
                }
                Spacer()
                if let d = p.at { Text(ChatsView.short(d, lang.isArabic)).font(.system(size: 12)).foregroundColor(Theme.muted) }
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassPanel()
    }

    private func pollRow(_ p: FeedPost, _ o: PollOption) -> some View {
        let total = max(1, p.options.reduce(0) { $0 + $1.votes })
        let mine = p.myVote == o.id
        return Button { Task { await vote(p, o) } } label: {
            ZStack(alignment: .leading) {
                GeometryReader { geo in
                    Rectangle().fill(mine ? Theme.accent.opacity(0.35) : Theme.hairline.opacity(0.6))
                        .frame(width: geo.size.width * CGFloat(o.votes) / CGFloat(total))
                }
                HStack {
                    Text(o.label).font(.system(size: 14, weight: mine ? .semibold : .regular)).foregroundColor(Theme.text)
                    Spacer()
                    Text("\(o.votes)").font(.system(size: 13)).foregroundColor(Theme.muted)
                }
                .padding(.horizontal, 12).padding(.vertical, 9)
            }
            .frame(height: 38)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
    }

    private func load(next: Bool = false) async {
        if Preview.on {
            // CI screenshot fixture only.
            posts = [
                FeedPost(id: "1", kind: "text", body: "Anyone up for a walk by the Nile this weekend? (CI fixture)", at: Date(), media: nil, question: "", options: [], myVote: nil, likes: 4, liked: false, comments: 2),
                FeedPost(id: "2", kind: "poll", body: "", at: Date(), media: nil, question: "Where should we meet? (CI fixture)",
                         options: [PollOption(id: "a", label: "Zamalek", votes: 6), PollOption(id: "b", label: "Maadi", votes: 3)],
                         myVote: "a", likes: 9, liked: true, comments: 5)
            ]
            loading = false
            return
        }
        if !next { loading = true; more = true }
        failed = false
        do {
            var args: [String: Any] = ["p_limit": 20]
            if next, let before = posts.last?.at { args["p_before"] = isoFrac.string(from: before) }
            let d = try await API.rpc("feed_list", args)
            let rows = (try? JSONSerialization.jsonObject(with: d) as? [[String: Any]]) ?? []
            let parsed = rows.compactMap { FeedPost.parse($0) }
            posts = next ? posts + parsed : parsed
            if parsed.isEmpty { self.more = false }
            loading = false
        } catch APIError.unauthorized {
            session.signOut()
        } catch { loading = false; failed = true }
    }

    private func replace(_ p: FeedPost) {
        if let i = posts.firstIndex(where: { $0.id == p.id }) { posts[i] = p }
    }

    private func toggleLike(_ p: FeedPost) async {
        if Preview.on {
            replace(FeedPost(id: p.id, kind: p.kind, body: p.body, at: p.at, media: p.media, question: p.question,
                             options: p.options, myVote: p.myVote, likes: p.likes + (p.liked ? -1 : 1), liked: !p.liked, comments: p.comments))
            return
        }
        guard let d = try? await API.rpc("feed_set_like", ["p_post": p.id, "p_liked": !p.liked]),
              let r = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return }
        replace(FeedPost(id: p.id, kind: p.kind, body: p.body, at: p.at, media: p.media, question: p.question,
                         options: p.options, myVote: p.myVote, likes: r["like_count"] as? Int ?? p.likes,
                         liked: r["liked"] as? Bool ?? !p.liked, comments: p.comments))
    }

    private func vote(_ p: FeedPost, _ o: PollOption) async {
        let clear = p.myVote == o.id
        if Preview.on {
            let opts = p.options.map { PollOption(id: $0.id, label: $0.label, votes: max(0, $0.votes + (clear ? ($0.id == o.id ? -1 : 0) : ($0.id == o.id ? 1 : 0)))) }
            replace(FeedPost(id: p.id, kind: p.kind, body: p.body, at: p.at, media: p.media, question: p.question,
                             options: opts, myVote: clear ? nil : o.id, likes: p.likes, liked: p.liked, comments: p.comments))
            return
        }
        let d = try? await API.rpc("feed_vote", ["p_post": p.id, "p_option": clear ? NSNull() : o.id])
        guard let d = d, let r = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
              let updated = FeedPost.parse(r) else { return }
        replace(updated)
    }
}

struct Comment: Identifiable {
    let id: String
    let body: String
    let displayName: String
    let username: String
    let parentId: String?
    let mine: Bool
}

struct CommentsSheet: View {
    @EnvironmentObject var lang: Lang
    @Environment(\.dismiss) private var dismiss
    let post: FeedPost
    @State private var items: [Comment] = []
    @State private var text = ""
    @State private var loading = true
    @State private var sending = false
    @State private var replyTo: Comment?

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            VStack(spacing: 0) {
                HStack {
                    Text("\(items.count)").font(.system(size: 17, weight: .semibold)).foregroundColor(Theme.text)
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").foregroundColor(Theme.muted)
                            .padding(10).background(Theme.panel).clipShape(Circle())
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, 12)

                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        if loading { ProgressView().tint(.white).padding(.top, 30) }
                        ForEach(items) { c in
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(c.displayName.isEmpty ? c.username : c.displayName)
                                        .font(.system(size: 13, weight: .semibold)).foregroundColor(Theme.text)
                                    if c.mine { Text(lang.t("you")).font(.system(size: 11)).foregroundColor(Theme.accent) }
                                }
                                Text(c.body).font(.system(size: 14)).foregroundColor(Theme.text)
                                if let pid = c.parentId, let parent = items.first(where: { $0.id == pid }) {
                                    Text(parent.body).font(.system(size: 11)).foregroundColor(Theme.muted).lineLimit(1)
                                }
                            }
                            .padding(10).frame(maxWidth: .infinity, alignment: .leading).glassPanel()
                            .onLongPressGesture { replyTo = c }
                        }
                    }
                    .padding(.horizontal, 16).padding(.bottom, 12)
                }

                HStack(spacing: 10) {
                    TextField("", text: $text, axis: .vertical)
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
                .padding(.horizontal, 16).padding(.vertical, 10)
                .overlay(Rectangle().fill(Theme.hairline).frame(height: 1), alignment: .top)
            }
        }
        .task { await load() }
    }

    private func load() async {
        if Preview.on {
            items = [Comment(id: "1", body: "Count me in (CI fixture)", displayName: "Sample One", username: "sample_one", parentId: nil, mine: false),
                     Comment(id: "2", body: "Same here", displayName: "Bebo Preview", username: "preview_user", parentId: "1", mine: true)]
            loading = false
            return
        }
        let d = try? await API.rpc("feed_list_comments", ["p_post": post.id, "p_limit": 50])
        let rows = (try? JSONSerialization.jsonObject(with: d ?? Data()) as? [[String: Any]]) ?? []
        items = rows.compactMap { r in
            guard let id = r["id"] as? String else { return nil }
            return Comment(id: id, body: r["body"] as? String ?? "", displayName: r["display_name"] as? String ?? "",
                           username: r["username"] as? String ?? "", parentId: r["parent_id"] as? String,
                           mine: r["mine"] as? Bool ?? false)
        }
        loading = false
    }

    private func send() async {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        sending = true
        if Preview.on {
            items.append(Comment(id: UUID().uuidString, body: t, displayName: "Bebo Preview", username: "preview_user",
                                 parentId: replyTo?.id, mine: true))
            text = ""; replyTo = nil; sending = false
            return
        }
        var args: [String: Any] = ["p_post": post.id, "p_id": UUID().uuidString, "p_body": t]
        if let r = replyTo { args["p_parent"] = r.id }
        try? await API.rpc("feed_add_comment", args)
        text = ""; replyTo = nil; sending = false
        await load()
    }
}
