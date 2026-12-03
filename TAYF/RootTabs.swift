import SwiftUI

enum Tab: Int, CaseIterable {
    case forYou, discover, myOutings, chats, search
    var key: String {
        switch self {
        case .forYou: return "forYou"
        case .discover: return "discover"
        case .myOutings: return "myOutings"
        case .chats: return "chatsTab"
        case .search: return "searchTab"
        }
    }
    var symbol: String {
        switch self {
        case .forYou: return "sparkles"
        case .discover: return "safari"
        case .myOutings: return "calendar"
        case .chats: return "bubble.left.and.bubble.right"
        case .search: return "magnifyingglass"
        }
    }
    var color: Color {
        switch self {
        case .discover: return Theme.navDiscover
        case .chats: return Theme.navChat
        case .search: return Theme.navSearch
        case .forYou, .myOutings: return Theme.navAccount
        }
    }
}

struct RootTabs: View {
    @EnvironmentObject var lang: Lang
    @State private var tab: Tab = Tab(rawValue: Int(ProcessInfo.processInfo.environment["TAYF_PREVIEW_TAB"] ?? "") ?? 1) ?? .discover   // Discover (1) is the default tab
    @State private var showProfile = ProcessInfo.processInfo.environment["TAYF_PREVIEW_PROFILE"] == "1"
    @State private var showDash = ProcessInfo.processInfo.environment["TAYF_PREVIEW_DASH"] == "1"
    @State private var showInvites = ProcessInfo.processInfo.environment["TAYF_PREVIEW_INVITES"] == "1"
    @State private var inviteCount = 0

    var body: some View {
        ZStack(alignment: .bottom) {
            Theme.background.ignoresSafeArea()
            VStack(spacing: 0) {
                if tab == .discover { DiscoverHeader(onProfile: { showProfile = true }, onBell: { showInvites = true }, badge: inviteCount) }
                switch tab {
                case .discover: DiscoverView()
                case .myOutings: MyOutingsView()
                case .chats: ChatsView()
                case .search: SearchView()
                case .forYou: FeedView()
                }
            }
            LiquidNav(selected: $tab)
                .padding(.horizontal, 16).padding(.bottom, 8)
        }
        .fullScreenCover(isPresented: $showProfile) { ProfileView() }
        .fullScreenCover(isPresented: $showDash) { DashboardView() }
        .sheet(isPresented: $showInvites) { InvitesView() }
        .task { await pollInvites() }
    }

    // The Android build polls the invite badge every 30 seconds; this does the same.
    private func pollInvites() async {
        if ProcessInfo.processInfo.environment["TAYF_PREVIEW_HOME"] == "1" { return }
        while !Task.isCancelled {
            if let me = API.userId() {
                let g = (try? await API.get("social_invitations?select=id&recipient_id=eq.\(me)&status=eq.pending&limit=100"))?.count ?? 0
                let o = (try? await API.get("outing_invitations?select=id,user_id&status=eq.pending&limit=100"))?
                    .filter { ($0["user_id"] as? String) == me }.count ?? 0
                inviteCount = g + o
            }
            try? await Task.sleep(nanoseconds: 30_000_000_000)
        }
    }
}

struct DiscoverHeader: View {
    @EnvironmentObject var lang: Lang
    var onProfile: () -> Void
    var onBell: () -> Void
    var badge: Int = 0
    var body: some View {
        HStack {
            Text(lang.t("discover")).font(.system(size: 34, weight: .heavy)).foregroundColor(Theme.text)
            Spacer()
            Button(action: onBell) {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: "bell").foregroundColor(Theme.muted)
                    if badge > 0 {
                        Circle().fill(Theme.navSearch).frame(width: 7, height: 7).offset(x: 3, y: -2)
                    }
                }
            }
            Button(action: onProfile) {
                Circle().fill(Theme.panel).frame(width: 34, height: 34)
                    .overlay(Circle().stroke(Theme.hairline, lineWidth: 1))
            }
        }
        .padding(.horizontal, 20).padding(.top, 8)
    }
}

struct LiquidNav: View {
    @Binding var selected: Tab
    @Namespace private var blob
    var body: some View {
        HStack(spacing: 0) {
            ForEach(Tab.allCases, id: \.rawValue) { t in
                ZStack {
                    if selected == t {
                        Capsule().fill(t.color.opacity(0.22))
                            .overlay(Capsule().stroke(t.color.opacity(0.5), lineWidth: 1))
                            .matchedGeometryEffect(id: "blob", in: blob)
                    }
                    Image(systemName: t.symbol).font(.system(size: 20, weight: .medium))
                        .foregroundColor(selected == t ? t.color : Theme.muted)
                }
                .frame(maxWidth: .infinity).frame(height: 52)
                .contentShape(Rectangle())
                .onTapGesture { withAnimation(.spring(response: 0.4, dampingFraction: 0.72)) { selected = t } }
            }
        }
        .padding(6)
        .background(.ultraThinMaterial)
        .background(Theme.panel.opacity(0.6))
        .clipShape(Capsule())
        .overlay(Capsule().stroke(Theme.hairline, lineWidth: 1))
    }
}
