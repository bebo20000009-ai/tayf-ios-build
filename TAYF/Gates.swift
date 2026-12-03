import SwiftUI
import UIKit
import PhotosUI

/// Login -> attestation gate -> profile gate -> Home. Any error fails closed with a retry.
struct GateView: View {
    @EnvironmentObject var lang: Lang
    @EnvironmentObject var session: Session
    enum Phase { case loading, failed, attest, suspended, needsUsername, needsProfile, ready }
    @State private var state: Phase = .loading

    var body: some View {
        Group {
            switch state {
            case .loading:
                Splash { ProgressView().tint(.white) }
            case .failed:
                Splash {
                    VStack(spacing: 14) {
                        Text(lang.t("noConnection")).foregroundColor(Theme.text)
                        Button(lang.t("retry")) { Task { await load() } }
                            .foregroundColor(Theme.accent)
                    }
                }
            case .suspended:
                Splash { Text(lang.t("ageSuspended")).foregroundColor(Theme.text)
                    .multilineTextAlignment(.center).padding(30) }
            case .attest:
                AttestationView { Task { await load() } }
            case .needsUsername:
                UsernameView { Task { await load() } }
            case .needsProfile:
                ProfileGateView { Task { await load() } }
            case .ready:
                RootTabs()
            }
        }
        .task { await load() }
    }

    private func load() async {
        if ProcessInfo.processInfo.environment["TAYF_PREVIEW_HOME"] == "1" { state = .ready; return }
        if ProcessInfo.processInfo.environment["TAYF_PREVIEW_GATE"] == "1" { state = .needsProfile; return }
        guard let uid = API.userId() else { state = .failed; return }
        do {
            let el = try await API.get("account_eligibility?select=suspended&user_id=eq.\(uid)")
            guard let row = el.first else { state = .attest; return }
            if (row["suspended"] as? Bool) == true { state = .suspended; return }
            // Profile gate: only definitive missing data locks the user out; a transient
            // failure in either check fails open, as the Android build does.
            var needsGate = false
            var nameMissing = false
            do {
                let pr = try await API.get("account_profiles?select=username,gender&id=eq.\(uid)")
                if let row = pr.first {
                    nameMissing = ((row["username"] as? String) ?? "").isEmpty
                    needsGate = ((row["gender"] as? String) ?? "").isEmpty
                } else {
                    needsGate = true
                }
            } catch APIError.unauthorized {
                session.signOut(); return
            } catch { }
            if nameMissing { state = .needsUsername; return }
            if !needsGate {
                if let photo = await API.avatarExists("tayf-profile-avatars/\(uid)/avatar.jpg") {
                    needsGate = !photo
                }
            }
            state = needsGate ? .needsProfile : .ready
        } catch APIError.unauthorized {
            session.signOut()
        } catch {
            state = .failed
        }
    }
}

struct Splash<Content: View>: View {
    let content: Content
    init(@ViewBuilder content: () -> Content) { self.content = content() }
    var body: some View {
        ZStack { Theme.background.ignoresSafeArea(); content }
    }
}

struct AttestationView: View {
    @EnvironmentObject var lang: Lang
    var done: () -> Void
    @State private var dob = Calendar.current.date(byAdding: .year, value: -18, to: Date()) ?? Date()
    @State private var agreed = false
    @State private var busy = false
    @State private var failed = false

    var body: some View {
        Splash {
            VStack(alignment: .leading, spacing: 20) {
                DatePicker("", selection: $dob, in: ...Date(), displayedComponents: .date)
                    .datePickerStyle(.wheel).labelsHidden().frame(maxWidth: .infinity)
                    .environment(\.locale, Locale(identifier: "en_US"))
                Toggle(isOn: $agreed) {
                    Text(lang.t("ageAttest")).foregroundColor(Theme.text).font(.system(size: 15))
                }.tint(Theme.accent)
                if failed { Text(lang.t("attestFailed")).foregroundColor(.red).font(.system(size: 14)) }
                Button(action: submit) {
                    Text(lang.t("continueStr")).font(.system(size: 17, weight: .semibold))
                        .foregroundColor(.black).frame(maxWidth: .infinity).frame(height: 52)
                        .background(agreed ? Color.white : Color.white.opacity(0.35))
                        .clipShape(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
                }.disabled(!agreed || busy)
            }
            .padding(24)
        }
    }

    private func submit() {
        busy = true; failed = false
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; f.locale = Locale(identifier: "en_US_POSIX")
        let birth = f.string(from: dob)
        Task {
            do {
                try await API.rpc("account_attest_adult", ["birth_date": birth, "accepted": true, "terms": "pilot-draft-1"])
                busy = false; done()
            } catch { busy = false; failed = true }
        }
    }
}

struct UsernameView: View {
    @EnvironmentObject var lang: Lang
    var done: () -> Void
    @State private var name = ""
    @State private var busy = false
    @State private var errText: String?

    private var valid: Bool {
        let ok = name.range(of: "^[A-Za-z0-9_.]{3,30}$", options: .regularExpression) != nil
        return ok
    }

    var body: some View {
        Splash {
            VStack(alignment: .leading, spacing: 14) {
                Text(lang.t("usernameLabel")).foregroundColor(Theme.text).font(.system(size: 22, weight: .bold))
                TextField("", text: $name).textInputAutocapitalization(.never).autocorrectionDisabled()
                    .padding(14).foregroundColor(Theme.text).glassPanel()
                Text(lang.t("usernameRules")).foregroundColor(Theme.muted).font(.system(size: 13))
                if let e = errText { Text(e).foregroundColor(.red).font(.system(size: 14)) }
                Button(action: submit) {
                    Text(lang.t("continueStr")).font(.system(size: 17, weight: .semibold))
                        .foregroundColor(.black).frame(maxWidth: .infinity).frame(height: 52)
                        .background(valid ? Color.white : Color.white.opacity(0.35))
                        .clipShape(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
                }.disabled(!valid || busy)
            }
            .padding(24)
        }
    }

    private func submit() {
        busy = true; errText = nil
        Task {
            do { try await API.rpc("set_username", ["new_username": name]); busy = false; done() }
            catch { busy = false; errText = lang.t("usernameSearchError") }
        }
    }
}

struct ProfileGateView: View {
    @EnvironmentObject var lang: Lang
    @EnvironmentObject var session: Session
    var done: () -> Void
    @State private var gender = ""
    @State private var avatar: UIImage?
    @State private var pickItem: PhotosPickerItem?
    @State private var picking = false
    @State private var uploading = false
    @State private var busy = false
    @State private var errText: String?

    var body: some View {
        Splash {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(lang.t("gateBody")).foregroundColor(Theme.text).font(.system(size: 15))
                    Button { picking = true } label: {
                        ZStack {
                            Circle().fill(Theme.panel).frame(width: 92, height: 92)
                                .overlay(Circle().stroke(Theme.hairline, lineWidth: 1))
                            if let a = avatar {
                                Image(uiImage: a).resizable().scaledToFill()
                                    .frame(width: 92, height: 92).clipShape(Circle())
                            } else {
                                Image(systemName: "camera").font(.system(size: 26)).foregroundColor(Theme.muted)
                            }
                            if uploading {
                                Circle().fill(Color.black.opacity(0.5)).frame(width: 92, height: 92)
                                ProgressView().tint(.white)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .center)
                    if avatar == nil && !uploading {
                        Text(lang.t("gatePhotoNeeded")).foregroundColor(Theme.muted).font(.system(size: 13))
                    }

                    Text(lang.t("genderLabel")).foregroundColor(Theme.muted).font(.system(size: 13))
                    HStack(spacing: 8) {
                        FilterChip(text: lang.t("male"), on: gender == "male") { gender = "male" }
                        FilterChip(text: lang.t("female"), on: gender == "female") { gender = "female" }
                        Spacer()
                    }
                    if let e = errText { Text(e).foregroundColor(.red).font(.system(size: 14)) }
                    Button(action: submit) {
                        Text(busy ? lang.t("saving") : lang.t("save")).font(.system(size: 17, weight: .semibold))
                            .foregroundColor(.black).frame(maxWidth: .infinity).frame(height: 52)
                            .background(avatar != nil && !gender.isEmpty ? Color.white : Color.white.opacity(0.35))
                            .clipShape(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
                    }
                    .disabled(avatar == nil || gender.isEmpty || busy || uploading)
                }
                .padding(24)
            }
        }
        .environment(\.layoutDirection, lang.isArabic ? .rightToLeft : .leftToRight)
        .photosPicker(isPresented: $picking, selection: $pickItem, matching: .images)
        .onChange(of: pickItem) { item in
            guard let item = item else { return }
            Task { await upload(item) }
        }
        .task { await loadAvatar() }
    }

    private func loadAvatar() async {
        guard let uid = API.userId() else { return }
        if let d = await API.imageData("tayf-profile-avatars/\(uid)/avatar.jpg"), let img = UIImage(data: d) {
            avatar = img
        }
    }

    private func upload(_ item: PhotosPickerItem) async {
        uploading = true
        guard let data = try? await item.loadTransferable(type: Data.self),
              let img = UIImage(data: data), let uid = API.userId(),
              let jpeg = ProfileView.shrink(img) else { uploading = false; return }
        do {
            try await API.upload("tayf-profile-avatars/\(uid)/avatar.jpg", jpeg, contentType: "image/jpeg")
            avatar = UIImage(data: jpeg)
        } catch APIError.unauthorized {
            session.signOut()
        } catch { errText = lang.t("photoSaveFailed") }
        uploading = false
    }

    private func submit() {
        guard let uid = API.userId() else { return }
        busy = true; errText = nil
        Task {
            do {
                try await API.patch("account_profiles?id=eq.\(uid)", ["gender": gender])
                busy = false
                done()
            } catch APIError.unauthorized {
                session.signOut()
            } catch {
                busy = false; errText = lang.t("saveFailed")
            }
        }
    }
}
