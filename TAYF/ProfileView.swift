import SwiftUI

struct ProfileView: View {
    @EnvironmentObject var lang: Lang
    @EnvironmentObject var session: Session
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var username = ""

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Text(lang.t("profileTitle")).font(.system(size: 34, weight: .heavy)).foregroundColor(Theme.text)
                        Spacer()
                        Button { dismiss() } label: {
                            Image(systemName: "xmark").foregroundColor(Theme.muted)
                                .padding(10).background(Theme.panel).clipShape(Circle())
                        }
                    }
                    HStack(spacing: 14) {
                        Circle().fill(Theme.panel).frame(width: 64, height: 64)
                            .overlay(Circle().stroke(Theme.hairline, lineWidth: 1))
                            .overlay(Image(systemName: "person.fill").foregroundColor(Theme.muted))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(username.isEmpty ? lang.t("account") : "@" + username)
                                .font(.system(size: 20, weight: .bold)).foregroundColor(Theme.text)
                        }
                        Spacer()
                    }
                    .padding(14).glassPanel()

                    VStack(spacing: 0) {
                        Row(title: "English", selected: !lang.isArabic) { lang.isArabic = false }
                        Divider().background(Theme.hairline)
                        Row(title: "العربية", selected: lang.isArabic) { lang.isArabic = true }
                    }.glassPanel()

                    VStack(spacing: 0) {
                        Row(title: lang.t("legalGuidelines"), chevron: true) { open("https://gettayf.pages.dev/legal#guidelines") }
                        Divider().background(Theme.hairline)
                        Row(title: lang.t("legalTerms"), chevron: true) { open("https://gettayf.pages.dev/legal#terms") }
                        Divider().background(Theme.hairline)
                        Row(title: lang.t("legalPrivacy"), chevron: true) { open("https://gettayf.pages.dev/legal#privacy") }
                    }.glassPanel()

                    Button { session.signOut(); dismiss() } label: {
                        Text(lang.t("signOut")).font(.system(size: 17, weight: .semibold))
                            .foregroundColor(Color(hex: 0xFF6B6B)).frame(maxWidth: .infinity).frame(height: 52)
                            .glassPanel()
                    }
                }
                .padding(20)
            }
        }
        .task { await loadName() }
    }

    private func open(_ s: String) { if let u = URL(string: s) { openURL(u) } }

    private func loadName() async {
        if ProcessInfo.processInfo.environment["TAYF_PREVIEW_HOME"] == "1" { username = "preview_user"; return }
        guard let uid = API.userId(),
              let rows = try? await API.get("account_profiles?select=username&id=eq.\(uid)") else { return }
        username = (rows.first?["username"] as? String) ?? ""
    }
}

struct Row: View {
    let title: String
    var selected: Bool = false
    var chevron: Bool = false
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack {
                Text(title).foregroundColor(Theme.text).font(.system(size: 16))
                Spacer()
                if selected { Image(systemName: "checkmark").foregroundColor(Theme.accent) }
                if chevron { Image(systemName: "chevron.forward").foregroundColor(Theme.muted).font(.system(size: 13)) }
            }
            .padding(.horizontal, 16).frame(height: 52).contentShape(Rectangle())
        }
    }
}
