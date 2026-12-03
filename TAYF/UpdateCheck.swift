import SwiftUI
import UIKit

/// Optional "update" block of https://tayf-app.pages.dev/app-config.json, same contract as Android.
struct AppUpdate: Identifiable, Equatable {
    let id: Int              // versionCode
    let versionName: String
    let url: URL
    let required: Bool       // minVersionCode > installed
    let notesAr: String
    let notesEn: String
}

enum UpdateCheck {
    /// iOS has no installable target yet: the shared block only carries an Android .apk, and the builder
    /// asked for the sheet to stay hidden on iOS until the config grows an iosUrl. Flip this when it does.
    static let enabled = false

    /// No query string on this URL: tayf-app.pages.dev answers /app-config.json?x=... with the site's HTML.
    static let configURL = URL(string: "https://tayf-app.pages.dev/app-config.json")!
    static let snoozeKey = "tayf.update.snooze"
    static let snoozeSeconds: Double = 24 * 60 * 60

    /// Installed build number, read from CFBundleVersion.
    static var installedCode: Int {
        Int(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "") ?? 0
    }

    /// apkUrl must be https on tayf-app.pages.dev (subdomains ok, no userinfo); anything else is ignored.
    static func hostAllowed(_ u: URL) -> Bool {
        guard u.scheme?.lowercased() == "https", u.user == nil, u.password == nil,
              let h = u.host?.lowercased() else { return false }
        return h == "tayf-app.pages.dev" || h.hasSuffix(".tayf-app.pages.dev")
    }

    static func clip(_ s: String, _ max: Int) -> String {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.count <= max ? t : String(t.prefix(max))
    }

    /// Returns nil for a missing/invalid block, a version that is not newer, or a bad URL.
    static func parse(_ data: Data, installed: Int = installedCode) -> AppUpdate? {
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let b = root["update"] as? [String: Any] else { return nil }
        guard let code = b["versionCode"] as? Int, code > installed else { return nil }
        guard let raw = b["apkUrl"] as? String, let url = URL(string: raw), hostAllowed(url) else { return nil }
        let minCode = b["minVersionCode"] as? Int ?? 0
        var name = "\(code)"
        if let n = b["versionName"] as? String {
            let c = clip(n, 32)
            if !c.isEmpty { name = c }
        }
        var ar = "", en = ""
        if let notes = b["notes"] as? [String: Any] {
            ar = clip(notes["ar"] as? String ?? "", 300)
            en = clip(notes["en"] as? String ?? "", 300)
        }
        return AppUpdate(id: code, versionName: name, url: url, required: minCode > installed, notesAr: ar, notesEn: en)
    }

    static func snoozed(_ code: Int) -> Bool {
        guard let d = UserDefaults.standard.object(forKey: snoozeKey) as? [String: Any],
              (d["code"] as? Int) == code, let at = d["at"] as? Double else { return false }
        return Date().timeIntervalSince1970 - at < snoozeSeconds
    }

    static func snooze(_ code: Int) {
        UserDefaults.standard.set(["code": code, "at": Date().timeIntervalSince1970], forKey: snoozeKey)
    }

    /// Any failure (offline, HTML instead of JSON, bad block) means no prompt. It never blocks the app.
    static func fetch() async -> AppUpdate? {
        var req = URLRequest(url: configURL)
        req.timeoutInterval = 8
        req.cachePolicy = .reloadIgnoringLocalCacheData
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        guard let u = parse(data), !snoozed(u.id) else { return nil }
        return u
    }

    /// CI screenshot fixture only.
    static var preview: AppUpdate {
        AppUpdate(id: 20, versionName: "8.3.1", url: URL(string: "https://tayf-app.pages.dev/tayf.apk")!,
                  required: false,
                  notesAr: "إصلاحات في الشات، والخروجات بتفتح أسرع.",
                  notesEn: "Chat fixes, and outings open faster.")
    }
}

struct UpdateSheet: View {
    @EnvironmentObject var lang: Lang
    @Environment(\.dismiss) private var dismiss
    let update: AppUpdate

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            VStack(spacing: 14) {
                Image(systemName: "arrow.down.circle.fill")
                    .font(.system(size: 44)).foregroundColor(Theme.accent).padding(.top, 8)
                Text(lang.t("updateTitle")).font(.system(size: 24, weight: .heavy))
                    .foregroundColor(Theme.text).multilineTextAlignment(.center)
                Text(bodyText).font(.system(size: 15)).foregroundColor(Theme.text)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                let notes = lang.isArabic ? update.notesAr : update.notesEn
                if !notes.isEmpty {
                    Text(notes).font(.system(size: 13)).foregroundColor(Theme.muted)
                        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity).padding(14).glassPanel()
                }
                Spacer(minLength: 0)
                Button {
                    UIApplication.shared.open(update.url)
                    if !update.required { dismiss() }
                } label: {
                    Text(lang.t("updateNow")).font(.system(size: 17, weight: .semibold)).foregroundColor(.black)
                        .frame(maxWidth: .infinity).frame(height: 52)
                        .background(Theme.accent).clipShape(Capsule())
                }
                if !update.required {
                    Button {
                        UpdateCheck.snooze(update.id)
                        dismiss()
                    } label: {
                        Text(lang.t("updateLater")).font(.system(size: 16)).foregroundColor(Theme.muted)
                            .frame(maxWidth: .infinity).frame(height: 44)
                    }
                }
            }
            .padding(24)
        }
        .environment(\.layoutDirection, lang.isArabic ? .rightToLeft : .leftToRight)
        .interactiveDismissDisabled(update.required)
    }

    private var bodyText: String {
        lang.t("updateBody").replacingOccurrences(of: "<versionName>", with: update.versionName)
    }
}
