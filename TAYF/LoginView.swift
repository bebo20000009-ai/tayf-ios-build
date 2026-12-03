import SwiftUI

struct LoginView: View {
    @EnvironmentObject var lang: Lang
    @EnvironmentObject var session: Session
    @StateObject private var auth = AuthService()
    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            RadialGradient(colors: [Theme.accent.opacity(0.28), .clear],
                           center: .top, startRadius: 0, endRadius: 380)
                .ignoresSafeArea()
            VStack(spacing: 18) {
                Spacer()
                Image("Mascot").resizable().scaledToFit().frame(width: 150, height: 150)
                    .clipShape(RoundedRectangle(cornerRadius: 34, style: .continuous))
                Text(lang.t("appName")).font(.system(size: 44, weight: .heavy))
                    .foregroundColor(Theme.text)
                Spacer()
                Button(action: { auth.signIn(session: session) }) {
                    Text(lang.t("googleCta")).font(.system(size: 17, weight: .semibold))
                        .foregroundColor(.black)
                        .frame(maxWidth: .infinity).frame(height: 54)
                        .background(Color.white)
                        .clipShape(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
                }
                .disabled(auth.busy)
                .padding(.horizontal, 24).padding(.bottom, 40)
            }
        }
    }
}
