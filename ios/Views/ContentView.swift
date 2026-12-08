import SwiftUI

struct ContentView: View {
    @StateObject private var auth = AuthViewModel()

    var body: some View {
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
        .preferredColorScheme(.dark)
    }
}
