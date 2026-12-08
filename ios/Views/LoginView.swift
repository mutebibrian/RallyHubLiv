import SwiftUI

struct LoginView: View {
    @ObservedObject var auth: AuthViewModel
    @State private var tab: LoginTab = .marshal

    // Marshal fields
    @State private var username = ""
    @State private var password = ""

    // Driver fields
    @State private var carNumber = ""
    @State private var pin = ""

    enum LoginTab { case marshal, driver }

    var body: some View {
        ScrollView {
            VStack(spacing: 28) {
                // Logo
                VStack(spacing: 6) {
                    Text("🏁")
                        .font(.system(size: 56))
                    Text("RALLYHUB")
                        .font(.system(size: 32, weight: .black, design: .rounded))
                        .foregroundColor(.rhGold)
                        .tracking(4)
                    Text("Marshal & Driver Live Portal")
                        .font(.caption)
                        .foregroundColor(.rhFG2)
                }
                .padding(.top, 60)

                // Tab picker
                Picker("Login as", selection: $tab) {
                    Text("🎯 Marshal").tag(LoginTab.marshal)
                    Text("🏎️ Driver").tag(LoginTab.driver)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)

                // Form
                VStack(spacing: 16) {
                    if tab == .marshal {
                        marshalForm
                    } else {
                        driverForm
                    }

                    // Error
                    if let err = auth.error {
                        Text(err)
                            .foregroundColor(.rhRed)
                            .font(.caption)
                            .multilineTextAlignment(.center)
                    }
                }
                .padding(.horizontal)

                Spacer(minLength: 40)
            }
        }
        .background(Color.rhBG.ignoresSafeArea())
        .onChange(of: tab) { _ in auth.error = nil }
    }

    // MARK: - Marshal form
    @ViewBuilder
    private var marshalForm: some View {
        VStack(spacing: 12) {
            Text("Marshal Login")
                .font(.headline)
                .foregroundColor(.rhGold)
                .frame(maxWidth: .infinity, alignment: .leading)

            VStack(alignment: .leading, spacing: 4) {
                Text("USERNAME").font(.caption2).foregroundColor(.rhFG2).tracking(1)
                TextField("", text: $username)
                    .autocapitalization(.none)
                    .disableAutocorrection(true)
                    .foregroundColor(.rhFG)
                    .accentColor(.rhGold)
                    .rhField()
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("PASSWORD").font(.caption2).foregroundColor(.rhFG2).tracking(1)
                SecureField("", text: $password)
                    .foregroundColor(.rhFG)
                    .accentColor(.rhGold)
                    .rhField()
            }

            Button("Login as Marshal") {
                Task { await auth.loginMarshal(username: username, password: password) }
            }
            .buttonStyle(GoldButton())
            .disabled(auth.isLoading)
            .overlay {
                if auth.isLoading { ProgressView().tint(.black) }
            }

            Text("Default admin: admin / Rally2026!")
                .font(.caption2)
                .foregroundColor(.rhFG2.opacity(0.6))
        }
        .rhCard()
    }

    // MARK: - Driver form
    @ViewBuilder
    private var driverForm: some View {
        VStack(spacing: 12) {
            Text("Driver Login")
                .font(.headline)
                .foregroundColor(.rhGold)
                .frame(maxWidth: .infinity, alignment: .leading)

            Text("Use your temporary PIN issued before the event")
                .font(.caption)
                .foregroundColor(.rhFG2)
                .frame(maxWidth: .infinity, alignment: .leading)

            VStack(alignment: .leading, spacing: 4) {
                Text("CAR NUMBER").font(.caption2).foregroundColor(.rhFG2).tracking(1)
                TextField("", text: $carNumber)
                    .keyboardType(.numberPad)
                    .font(.system(size: 28, weight: .bold, design: .monospaced))
                    .multilineTextAlignment(.center)
                    .foregroundColor(.rhFG)
                    .accentColor(.rhGold)
                    .rhField()
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("4-DIGIT PIN").font(.caption2).foregroundColor(.rhFG2).tracking(1)
                SecureField("", text: $pin)
                    .keyboardType(.numberPad)
                    .font(.system(size: 28, weight: .bold, design: .monospaced))
                    .multilineTextAlignment(.center)
                    .foregroundColor(.rhFG)
                    .accentColor(.rhGold)
                    .rhField()
            }

            Button("Login as Driver") {
                Task { await auth.loginDriver(car: carNumber, pin: pin) }
            }
            .buttonStyle(GoldButton())
            .disabled(auth.isLoading)
            .overlay {
                if auth.isLoading { ProgressView().tint(.black) }
            }
        }
        .rhCard()
    }
}
