import SwiftUI
import UIKit
import PhotosUI

struct ProfileView: View {
    @EnvironmentObject var lang: Lang
    @EnvironmentObject var session: Session
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @State private var username = ""
    @State private var savedUsername = ""
    @State private var displayName = ""
    @State private var gender = ""
    @State private var handleState = 0        // 0 none, 1 checking, 2 free, 3 taken
    @State private var saving = false
    @State private var notice = ""            // string key of the result message
    @State private var showSettings = ProcessInfo.processInfo.environment["TAYF_PREVIEW_SETTINGS"] == "1"
    @State private var showSupport = ProcessInfo.processInfo.environment["TAYF_PREVIEW_SUPPORT"] == "1"
    @State private var avatar: UIImage?
    @State private var pickItem: PhotosPickerItem?
    @State private var picking = false
    @State private var uploading = false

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
                        Button { picking = true } label: {
                            ZStack {
                                Avatar(name: displayName.isEmpty ? username : displayName, size: 64)
                                if let a = avatar {
                                    Image(uiImage: a).resizable().scaledToFill()
                                        .frame(width: 64, height: 64).clipShape(Circle())
                                }
                                if uploading {
                                    Circle().fill(Color.black.opacity(0.5)).frame(width: 64, height: 64)
                                    ProgressView().tint(.white)
                                }
                            }
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(displayName.isEmpty ? lang.t("account") : displayName)
                                .font(.system(size: 20, weight: .bold)).foregroundColor(Theme.text)
                            if !savedUsername.isEmpty {
                                Text("@" + savedUsername).font(.system(size: 14)).foregroundColor(Theme.muted)
                            }
                        }
                        Spacer()
                    }
                    .padding(14).glassPanel()

                    VStack(alignment: .leading, spacing: 10) {
                        Text(lang.t("displayNameLabel")).font(.system(size: 13, weight: .medium)).foregroundColor(Theme.muted)
                        TextField(lang.t("displayNameLabel"), text: $displayName)
                            .textInputAutocapitalization(.words).autocorrectionDisabled()
                            .foregroundColor(Theme.text).padding(12)
                            .background(Theme.panel).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                        HStack {
                            Text(lang.t("usernameLabel")).font(.system(size: 13, weight: .medium)).foregroundColor(Theme.muted)
                            Spacer()
                            if handleState == 1 { Text(lang.t("handleChecking")).font(.system(size: 12)).foregroundColor(Theme.muted) }
                            if handleState == 2 { Text(lang.t("handleFree")).font(.system(size: 12)).foregroundColor(Theme.navChat) }
                            if handleState == 3 { Text(lang.t("handleTaken")).font(.system(size: 12)).foregroundColor(Color(hex: 0xFF6B6B)) }
                        }
                        TextField(lang.t("usernameLabel"), text: $username)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                            .foregroundColor(Theme.text).padding(12)
                            .background(Theme.panel).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        Text(lang.t("usernameRules")).font(.system(size: 12)).foregroundColor(Theme.muted)

                        Text(lang.t("genderLabel")).font(.system(size: 13, weight: .medium)).foregroundColor(Theme.muted)
                        HStack(spacing: 8) {
                            FilterChip(text: lang.t("male"), on: gender == "male") { gender = "male" }
                            FilterChip(text: lang.t("female"), on: gender == "female") { gender = "female" }
                            Spacer()
                        }

                        if !notice.isEmpty {
                            Text(lang.t(notice)).font(.system(size: 13)).foregroundColor(Theme.accent)
                        }

                        Button { Task { await save() } } label: {
                            Text(saving ? lang.t("saving") : lang.t("save"))
                                .font(.system(size: 17, weight: .semibold)).foregroundColor(.black)
                                .frame(maxWidth: .infinity).frame(height: 48)
                                .background(Theme.accent).clipShape(Capsule())
                        }
                        .disabled(saving)
                    }
                    .padding(14).glassPanel()

                    VStack(spacing: 0) {
                        Row(title: lang.t("settingsTitle"), chevron: true) { showSettings = true }
                        Divider().background(Theme.hairline)
                        Row(title: lang.t("supportTitle"), chevron: true) { showSupport = true }
                    }.glassPanel()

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
        .photosPicker(isPresented: $picking, selection: $pickItem, matching: .images)
        .onChange(of: pickItem) { item in
            guard let item = item else { return }
            Task { await uploadAvatar(item) }
        }
        .sheet(isPresented: $showSettings) { SettingsView() }
        .sheet(isPresented: $showSupport) { SupportView() }
        .task { await load(); await loadAvatar() }
        .task(id: username) { await checkHandle() }
    }

    private func open(_ s: String) { if let u = URL(string: s) { openURL(u) } }

    private func load() async {
        if Preview.on { username = "preview_user"; savedUsername = "preview_user"; displayName = "Bebo Preview"; gender = "male"; return }
        guard let uid = API.userId(),
              let rows = try? await API.get("account_profiles?select=username,display_name,gender&id=eq.\(uid)"),
              let r = rows.first else { return }
        username = (r["username"] as? String) ?? ""
        savedUsername = username
        displayName = (r["display_name"] as? String) ?? ""
        gender = (r["gender"] as? String) ?? ""
    }

    private func loadAvatar() async {
        if Preview.on { return }
        guard let uid = API.userId() else { return }
        if let d = await API.imageData("tayf-profile-avatars/\(uid)/avatar.jpg") {
            avatar = UIImage(data: d)
        }
    }

    private func uploadAvatar(_ item: PhotosPickerItem) async {
        uploading = true
        defer { uploading = false }
        guard let data = try? await item.loadTransferable(type: Data.self),
              let img = UIImage(data: data), let uid = API.userId() else { return }
        guard let jpeg = Self.shrink(img) else { return }
        do {
            try await API.upload("tayf-profile-avatars/\(uid)/avatar.jpg", jpeg, contentType: "image/jpeg")
            avatar = UIImage(data: jpeg)
        } catch APIError.unauthorized {
            session.signOut()
        } catch { notice = "photoSaveFailed" }
    }

    static func shrink(_ img: UIImage, maxSide: CGFloat = 1024) -> Data? {
        let w = img.size.width, h = img.size.height
        let scale = min(1, maxSide / max(w, h))
        let size = CGSize(width: w * scale, height: h * scale)
        let renderer = UIGraphicsImageRenderer(size: size)
        let small = renderer.image { _ in img.draw(in: CGRect(origin: .zero, size: size)) }
        var q: CGFloat = 0.8
        var data = small.jpegData(compressionQuality: q)
        while let d = data, d.count > 1_000_000, q > 0.3 {
            q -= 0.1
            data = small.jpegData(compressionQuality: q)
        }
        return data
    }

    private func checkHandle() async {
        let h = username.trimmingCharacters(in: .whitespaces)
        guard h.count >= 3, h != savedUsername else { handleState = 0; return }
        guard validHandle(h) else { handleState = 0; return }
        handleState = 1
        if Preview.on { handleState = 2; return }
        try? await Task.sleep(nanoseconds: 400_000_000)
        if Task.isCancelled { return }
        guard let d = try? await API.rpc("social_search_usernames", ["p_query": h]),
              let arr = try? JSONSerialization.jsonObject(with: d) as? [[String: Any]] else { handleState = 0; return }
        handleState = arr.contains { (($0["username"] as? String) ?? "").lowercased() == h.lowercased() } ? 3 : 2
    }

    private func validHandle(_ h: String) -> Bool {
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._")
        return h.count >= 3 && h.count <= 30 && h.unicodeScalars.allSatisfy { allowed.contains($0) }
    }

    private func save() async {
        notice = ""
        if gender.isEmpty { notice = "pickGender"; return }
        if Preview.on { notice = "nameSaved"; return }
        guard let uid = API.userId() else { return }
        let name = displayName.trimmingCharacters(in: .whitespaces)
        let handle = username.trimmingCharacters(in: .whitespaces)
        saving = true
        do {
            try await API.patch("account_profiles?id=eq.\(uid)", ["display_name": name, "gender": gender])
            if handle != savedUsername {
                if !validHandle(handle) {
                    notice = "nameSavedInvalid"
                } else {
                    do {
                        try await API.rpc("set_username", ["new_username": handle])
                        savedUsername = handle
                        notice = "nameSaved"
                    } catch { notice = "nameSavedTaken" }
                }
            } else {
                notice = "nameSaved"
            }
        } catch APIError.unauthorized {
            saving = false; session.signOut(); return
        } catch {
            notice = "saveFailed"
        }
        saving = false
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
