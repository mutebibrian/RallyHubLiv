import Foundation
import SwiftUI

@MainActor
final class AuthViewModel: ObservableObject {
    @Published var user: UserInfo? = nil
    @Published var isLoading = false
    @Published var error: String? = nil

    var isLoggedIn: Bool { user != nil }

    func loginMarshal(username: String, password: String) async {
        guard !username.isEmpty, !password.isEmpty else {
            error = "Enter username and password"; return
        }
        isLoading = true; error = nil
        do {
            let r = try await APIService.shared.loginMarshal(username: username, password: password)
            if let e = r.error { error = e }
            else { user = r.user }
        } catch {
            self.error = error.localizedDescription
        }
        isLoading = false
    }

    func loginDriver(car: String, pin: String) async {
        guard !car.isEmpty, !pin.isEmpty else {
            error = "Enter car number and PIN"; return
        }
        isLoading = true; error = nil
        do {
            let r = try await APIService.shared.loginDriver(car: car, pin: pin)
            if let e = r.error { error = e }
            else { user = r.user }
        } catch {
            self.error = error.localizedDescription
        }
        isLoading = false
    }

    func logout() async {
        _ = try? await APIService.shared.logout()
        user = nil
        error = nil
    }
}
