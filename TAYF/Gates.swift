import SwiftUI

/// Login -> attestation gate -> profile gate -> Home. Any error fails closed with a retry.
struct GateView: View {
    @EnvironmentObject var lang: Lang
    @EnvironmentObject var session: Session
    enum Phase { case loading, failed, attest, suspended, needsUsername, ready }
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
            case .ready:
                RootTabs()
            }
        }
        .task { await load() }
    }

    private func load() async {
        if ProcessInfo.processInfo.environment["TAYF_PREVIEW_HOME"] == "1" { state = .ready; return }
        guard let uid = API.userId() else { state = .failed; return }
        do {
            let el = try await API.get("account_eligibility?select=suspended&user_id=eq.\(uid)")
            guard let row = el.first else { state = .attest; return }
            if (row["suspended"] as? Bool) == true { state = .suspended; return }
            let pr = try await API.get("account_profiles?select=username&id=eq.\(uid)")
            let name = (pr.first?["username"] as? String) ?? ""
            state = name.isEmpty ? .needsUsername : .ready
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
