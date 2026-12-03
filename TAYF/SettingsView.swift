import SwiftUI
import UIKit

struct SettingsView: View {
    @EnvironmentObject var lang: Lang
    @Environment(\.dismiss) private var dismiss
    @AppStorage("notif_messages") private var notifMessages = true
    @AppStorage("notif_outings") private var notifOutings = true
    @AppStorage("notif_invites") private var notifInvites = true
    @State private var copied = false
    @State private var showDash = false

    private var inviteID: String { Preview.on ? "00000000-0000-4000-8000-000000000000" : (API.userId() ?? "") }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Text(lang.t("settingsTitle")).font(.system(size: 34, weight: .heavy)).foregroundColor(Theme.text)
                        Spacer()
                        Button { dismiss() } label: {
                            Image(systemName: "xmark").foregroundColor(Theme.muted)
                                .padding(10).background(Theme.panel).clipShape(Circle())
                        }
                    }

                    Text(lang.t("notificationsTitle")).font(.system(size: 13, weight: .medium)).foregroundColor(Theme.muted)
                    VStack(spacing: 0) {
                        ToggleRow(title: lang.t("notifMessages"), on: $notifMessages)
                        Divider().background(Theme.hairline)
                        ToggleRow(title: lang.t("notifOutings"), on: $notifOutings)
                        Divider().background(Theme.hairline)
                        ToggleRow(title: lang.t("notifInvites"), on: $notifInvites)
                    }.glassPanel()

                    Text(lang.t("appearanceTitle")).font(.system(size: 13, weight: .medium)).foregroundColor(Theme.muted)
                    VStack(spacing: 0) {
                        Row(title: lang.t("appearanceDark"), selected: true) {}
                    }.glassPanel()

                    VStack(spacing: 0) {
                        Row(title: lang.t("ownerDashboard"), chevron: true) { showDash = true }
                    }.glassPanel()

                    Text(lang.t("inviteIdTitle")).font(.system(size: 13, weight: .medium)).foregroundColor(Theme.muted)
                    VStack(alignment: .leading, spacing: 10) {
                        Text(inviteID).font(.system(size: 14, design: .monospaced)).foregroundColor(Theme.text)
                            .textSelection(.enabled)
                        Text(lang.t("inviteIdNote")).font(.system(size: 12)).foregroundColor(Theme.muted)
                        Button {
                            UIPasteboard.general.string = inviteID
                            copied = true
                        } label: {
                            Text(copied ? lang.t("idCopied") : lang.t("copyId"))
                                .font(.system(size: 15, weight: .medium))
                                .foregroundColor(copied ? Theme.navChat : Theme.accent)
                                .frame(maxWidth: .infinity).frame(height: 44)
                                .background(Theme.panel).clipShape(Capsule())
                        }
                    }
                    .padding(14).glassPanel()
                }
                .padding(20)
            }
        }
        .sheet(isPresented: $showDash) { DashboardView() }
    }
}

struct ToggleRow: View {
    let title: String
    @Binding var on: Bool
    var body: some View {
        HStack {
            Text(title).foregroundColor(Theme.text).font(.system(size: 16))
            Spacer()
            Toggle("", isOn: $on).labelsHidden().tint(Theme.accent)
        }
        .padding(.horizontal, 16).frame(height: 52)
    }
}
