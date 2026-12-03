import SwiftUI

struct Outing: Identifiable {
    let id: String
    let title: String
    let section: String
    let city: String
    let budget: Int?
    let capacity: Int?
    let startsAt: Date?
    let cover: String?
}

struct DiscoverView: View {
    @EnvironmentObject var lang: Lang
    @EnvironmentObject var session: Session
    @State private var outings: [Outing] = []
    @State private var loading = true
    @State private var failed = false

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 14) {
                if loading { ProgressView().tint(.white).padding(.top, 40) }
                else if failed {
                    VStack(spacing: 12) {
                        Text(lang.t("noConnection")).foregroundColor(Theme.text)
                        Button(lang.t("retry")) { Task { await load() } }.foregroundColor(Theme.accent)
                    }.padding(.top, 40)
                } else if outings.isEmpty {
                    Text(lang.t("noOutings")).foregroundColor(Theme.muted).padding(.top, 40)
                } else {
                    ForEach(outings) { OutingCard(o: $0) }
                }
            }
            .padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 110)
        }
        .refreshable { await load() }
        .task { await load() }
    }

    private func load() async {
        if ProcessInfo.processInfo.environment["TAYF_PREVIEW_HOME"] == "1" {
            // CI screenshot fixture only (never used in a real session).
            outings = [
                Outing(id: "1", title: "Sample outing (CI fixture)", section: "Food", city: "Cairo", budget: 150, capacity: 6, startsAt: Date().addingTimeInterval(86400 * 3), cover: nil),
                Outing(id: "2", title: "Second sample (CI fixture)", section: "Sports", city: "Giza", budget: 80, capacity: 10, startsAt: Date().addingTimeInterval(86400 * 5), cover: nil),
            ]
            loading = false; return
        }
        loading = true; failed = false
        do {
            let rows = try await API.get("outing_proposals?select=id,title,section,budget_egp,starts_at,capacity,status,city,cover&order=starts_at.asc&limit=100")
            let iso = ISO8601DateFormatter(); iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            let iso2 = ISO8601DateFormatter()
            outings = rows.compactMap { (r: [String: Any]) -> Outing? in
                guard let id = r["id"] as? String else { return nil }
                let st = r["status"] as? String ?? ""
                if st == "cancelled" { return nil }
                let ds = r["starts_at"] as? String
                return Outing(id: id, title: r["title"] as? String ?? "", section: r["section"] as? String ?? "",
                              city: r["city"] as? String ?? "", budget: r["budget_egp"] as? Int,
                              capacity: r["capacity"] as? Int,
                              startsAt: ds.flatMap { iso.date(from: $0) ?? iso2.date(from: $0) },
                              cover: r["cover"] as? String)
            }
            loading = false
        } catch APIError.unauthorized {
            session.signOut()
        } catch { loading = false; failed = true }
    }
}

struct OutingCard: View {
    @EnvironmentObject var lang: Lang
    let o: Outing
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .bottomLeading) {
                Rectangle().fill(LinearGradient(colors: [Theme.myBubble, Theme.panel], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(height: 120)
                if let c = o.cover, let u = URL(string: c), c.hasPrefix("http") {
                    AsyncImage(url: u) { $0.resizable().scaledToFill() } placeholder: { Color.clear }
                        .frame(height: 120).clipped()
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            Text(o.title).font(.system(size: 18, weight: .bold)).foregroundColor(Theme.text)
            HStack(spacing: 8) {
                if !o.section.isEmpty { Chip(text: o.section) }
                if !o.city.isEmpty { Chip(text: o.city) }
                if let d = o.startsAt { Chip(text: Self.fmt(d, lang.isArabic)) }
            }
            HStack(spacing: 14) {
                if let b = o.budget { Text("\(lang.t("budgetLabel")): \(b) EGP").font(.system(size: 13)).foregroundColor(Theme.muted) }
                if let c = o.capacity { Text("\(lang.t("capacityLabel")): \(c)").font(.system(size: 13)).foregroundColor(Theme.muted) }
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassPanel()
    }
    static func fmt(_ d: Date, _ ar: Bool) -> String {
        let f = DateFormatter(); f.dateStyle = .medium; f.timeStyle = .short
        f.locale = Locale(identifier: ar ? "ar_EG" : "en_US"); return f.string(from: d)
    }
}

struct Chip: View {
    let text: String
    var body: some View {
        Text(text).font(.system(size: 12, weight: .medium)).foregroundColor(Theme.accent)
            .padding(.horizontal, 10).padding(.vertical, 4)
            .background(Theme.accent.opacity(0.14)).clipShape(Capsule())
    }
}
