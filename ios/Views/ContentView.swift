import SwiftUI

struct ContentView: View {
    @StateObject private var auth = AuthViewModel()
    @State private var showSplash = true

    var body: some View {
        ZStack {
            Group {
                if auth.isLoggedIn, let user = auth.user {
                    if user.type == "marshal" || user.role == "admin" {
                        MarshalRootView(user: user, auth: auth)
                    } else {
                        DriverRootView(user: user, auth: auth)
                    }
                } else {
                    LoginView(auth: auth)
                }
            }
            .background(Color.rhBG.ignoresSafeArea())

            if showSplash {
                SplashView {
                    withAnimation(.easeInOut(duration: 0.35)) { showSplash = false }
                }
                .transition(.opacity)
                .zIndex(1)
            }
        }
        .tint(.rhBrand)
        .preferredColorScheme(.light)
    }
}
